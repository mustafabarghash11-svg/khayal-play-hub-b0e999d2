CREATE TABLE public.site_content (id integer PRIMARY KEY DEFAULT 1 CHECK (id=1), data jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(data)='object'), updated_at timestamptz NOT NULL DEFAULT now());
GRANT SELECT ON public.site_content TO anon, authenticated;
GRANT INSERT, UPDATE ON public.site_content TO authenticated;
GRANT ALL ON public.site_content TO service_role;
ALTER TABLE public.site_content ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public site content" ON public.site_content FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Admin inserts site content" ON public.site_content FOR INSERT TO authenticated WITH CHECK (public.has_role(auth.uid(),'admin'));
CREATE POLICY "Admin updates site content" ON public.site_content FOR UPDATE TO authenticated USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));
INSERT INTO public.site_content(id,data) VALUES (1,'{}');
CREATE TRIGGER update_site_content_timestamp BEFORE UPDATE ON public.site_content FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
DROP POLICY "Authenticated users manage items" ON public.shop_items;
CREATE POLICY "Admins manage items" ON public.shop_items FOR ALL TO authenticated USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));
DROP POLICY "Authenticated users manage tournaments" ON public.tournaments;
CREATE POLICY "Admins manage tournaments" ON public.tournaments FOR ALL TO authenticated USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));
DROP POLICY "Users can update their own profile" ON public.profiles;
CREATE POLICY "Owner or admin updates profile" ON public.profiles FOR UPDATE TO authenticated USING (auth.uid()=user_id OR public.has_role(auth.uid(),'admin')) WITH CHECK (auth.uid()=user_id OR public.has_role(auth.uid(),'admin'));
CREATE OR REPLACE FUNCTION public.protect_profile_rewards() RETURNS trigger LANGUAGE plpgsql SET search_path=public AS $$ BEGIN
IF current_user IN ('anon','authenticated') AND NOT public.has_role(auth.uid(),'admin') THEN
 IF TG_OP='INSERT' THEN
  IF NEW.points<>0 OR NEW.xp<>0 OR NEW.level<>1 THEN RAISE EXCEPTION 'لا يمكنك تحديد النقاط أو المستوى'; END IF;
 ELSIF NEW.points IS DISTINCT FROM OLD.points OR NEW.xp IS DISTINCT FROM OLD.xp OR NEW.level IS DISTINCT FROM OLD.level OR NEW.user_id IS DISTINCT FROM OLD.user_id OR NEW.id IS DISTINCT FROM OLD.id THEN RAISE EXCEPTION 'تعديل النقاط والمستويات للأدمن فقط'; END IF;
END IF;
IF NEW.points<0 OR NEW.xp<0 THEN RAISE EXCEPTION 'النقاط وXP لا يمكن أن تكون سالبة'; END IF;
NEW.level:=GREATEST(1,NEW.xp/100+1);
RETURN NEW; END $$;
CREATE TRIGGER protect_profile_rewards BEFORE INSERT OR UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.protect_profile_rewards();
DROP POLICY "User roles are viewable by everyone" ON public.user_roles;
CREATE POLICY "Read own role or admin" ON public.user_roles FOR SELECT TO authenticated USING (user_id=auth.uid() OR public.has_role(auth.uid(),'admin'));
DROP POLICY "Users create own orders" ON public.shop_orders;
REVOKE INSERT ON public.shop_orders FROM anon, authenticated;
GRANT SELECT, UPDATE ON public.shop_orders TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.tournaments,public.shop_items,public.profiles,public.tournament_registrations,public.user_roles TO authenticated;
GRANT SELECT ON public.tournaments,public.shop_items,public.profiles,public.tournament_registrations,public.visitor_counter TO anon;
GRANT ALL ON public.tournaments,public.shop_items,public.profiles,public.tournament_registrations,public.user_roles,public.shop_orders,public.visitor_counter TO service_role;
DROP POLICY "Anyone can update counter" ON public.visitor_counter;
REVOKE UPDATE ON public.visitor_counter FROM anon, authenticated;
CREATE OR REPLACE FUNCTION public.admin_adjust_rewards(_user_id uuid,_points_delta integer DEFAULT 0,_xp_delta integer DEFAULT 0) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$ BEGIN
IF auth.uid() IS NULL OR NOT public.has_role(auth.uid(),'admin') THEN RAISE EXCEPTION 'للأدمن فقط'; END IF;
UPDATE public.profiles SET points=GREATEST(0,points+_points_delta),xp=GREATEST(0,xp+_xp_delta) WHERE user_id=_user_id;
IF NOT FOUND THEN RAISE EXCEPTION 'العضو غير موجود'; END IF;
END $$;
REVOKE ALL ON FUNCTION public.admin_adjust_rewards(uuid,integer,integer) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.admin_adjust_rewards(uuid,integer,integer) TO authenticated;
CREATE OR REPLACE FUNCTION public.admin_set_role(_user_id uuid,_role public.app_role) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$ BEGIN
IF auth.uid() IS NULL OR NOT public.has_role(auth.uid(),'admin') THEN RAISE EXCEPTION 'للأدمن فقط'; END IF;
LOCK TABLE public.user_roles IN SHARE ROW EXCLUSIVE MODE;
IF NOT EXISTS(SELECT 1 FROM public.profiles WHERE user_id=_user_id) THEN RAISE EXCEPTION 'العضو غير موجود'; END IF;
IF _role<>'admin' AND EXISTS(SELECT 1 FROM public.user_roles WHERE user_id=_user_id AND role='admin') AND (SELECT count(*) FROM public.user_roles WHERE role='admin')<=1 THEN RAISE EXCEPTION 'لا يمكن إزالة آخر أدمن'; END IF;
DELETE FROM public.user_roles WHERE user_id=_user_id;
INSERT INTO public.user_roles(user_id,role) VALUES(_user_id,_role);
END $$;
REVOKE ALL ON FUNCTION public.admin_set_role(uuid,public.app_role) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.admin_set_role(uuid,public.app_role) TO authenticated;
CREATE TABLE public.tournament_reward_history (user_id uuid NOT NULL, tournament_id uuid NOT NULL REFERENCES public.tournaments(id) ON DELETE CASCADE, PRIMARY KEY(user_id,tournament_id));
GRANT ALL ON public.tournament_reward_history TO service_role;
ALTER TABLE public.tournament_reward_history ENABLE ROW LEVEL SECURITY;
INSERT INTO public.tournament_reward_history(user_id,tournament_id) SELECT user_id,tournament_id FROM public.tournament_registrations ON CONFLICT DO NOTHING;
CREATE OR REPLACE FUNCTION public.validate_tournament_registration() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$ DECLARE t public.tournaments; BEGIN
SELECT * INTO t FROM public.tournaments WHERE id=NEW.tournament_id FOR UPDATE;
IF NOT FOUND OR t.status::text NOT IN ('open','upcoming') OR t.start_date<=now() THEN RAISE EXCEPTION 'التسجيل في هذه البطولة مغلق'; END IF;
IF (SELECT count(*) FROM public.tournament_registrations WHERE tournament_id=NEW.tournament_id)>=t.max_participants THEN RAISE EXCEPTION 'البطولة ممتلئة'; END IF;
RETURN NEW; END $$;
CREATE TRIGGER validate_tournament_registration BEFORE INSERT ON public.tournament_registrations FOR EACH ROW EXECUTE FUNCTION public.validate_tournament_registration();
CREATE OR REPLACE FUNCTION public.award_xp_on_registration() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$ BEGIN
INSERT INTO public.tournament_reward_history(user_id,tournament_id) VALUES(NEW.user_id,NEW.tournament_id) ON CONFLICT DO NOTHING;
IF FOUND THEN UPDATE public.profiles SET xp=xp+50,points=points+10 WHERE user_id=NEW.user_id; END IF;
RETURN NEW; END $$;
CREATE OR REPLACE FUNCTION public.redeem_shop_item(_item_id uuid,_user_notes text) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$ DECLARE v_user_id uuid:=auth.uid(); v_price integer; v_stock integer; v_active boolean; v_balance integer; v_order_id uuid; BEGIN
IF v_user_id IS NULL THEN RAISE EXCEPTION 'سجل دخول أولاً'; END IF;
SELECT price_points,stock,is_active INTO v_price,v_stock,v_active FROM public.shop_items WHERE id=_item_id FOR UPDATE;
IF NOT FOUND OR NOT v_active OR v_price<0 OR v_stock < -1 THEN RAISE EXCEPTION 'المنتج غير متاح'; END IF;
IF v_stock=0 THEN RAISE EXCEPTION 'نفدت الكمية'; END IF;
SELECT points INTO v_balance FROM public.profiles WHERE user_id=v_user_id FOR UPDATE;
IF NOT FOUND THEN RAISE EXCEPTION 'الملف الشخصي غير موجود'; END IF;
IF v_balance<v_price THEN RAISE EXCEPTION 'رصيد النقاط غير كافٍ'; END IF;
UPDATE public.profiles SET points=points-v_price WHERE user_id=v_user_id;
IF v_stock>0 THEN UPDATE public.shop_items SET stock=stock-1 WHERE id=_item_id; END IF;
INSERT INTO public.shop_orders(user_id,item_id,points_spent,user_notes) VALUES(v_user_id,_item_id,v_price,left(_user_notes,280)) RETURNING id INTO v_order_id;
RETURN v_order_id; END $$;
REVOKE ALL ON FUNCTION public.redeem_shop_item(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.redeem_shop_item(uuid,text) TO authenticated;