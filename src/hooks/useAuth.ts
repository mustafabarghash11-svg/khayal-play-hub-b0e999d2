import { useEffect, useRef, useState } from "react";
import type { Session, User } from "@supabase/supabase-js";
import { supabase } from "@/integrations/supabase/client";

import { hasAdminRole } from "@/lib/access-rules";

export type Profile = {
  id: string;
  user_id: string;
  display_name: string;
  avatar_url: string | null;
  discord_username: string | null;
  favorite_game: string | null;
  bio: string | null;
  points: number;
  xp: number;
  level: number;
};

export function useAuth() {
  const [session, setSession] = useState<Session | null>(null);
  const [user, setUser] = useState<User | null>(null);
  const [profile, setProfile] = useState<Profile | null>(null);
  const [isAdmin, setIsAdmin] = useState(false);
  const [loading, setLoading] = useState(true);

  const requestVersion = useRef(0);
  const active = useRef(false);

  async function loadProfile(userId: string) {
    const version = ++requestVersion.current;
    setLoading(true);
    setIsAdmin(false);
    const [{ data: p, error: profileError }, { data: roles, error: roleError }] = await Promise.all([
      supabase.from("profiles").select("*").eq("user_id", userId).maybeSingle(),
      supabase.from("user_roles").select("role").eq("user_id", userId),
    ]);
    if (!active.current || version !== requestVersion.current) return;
    setProfile(profileError ? null : p as Profile | null);
    setIsAdmin(!roleError && hasAdminRole(roles));
    setLoading(false);
  }

  useEffect(() => {
    active.current = true;
    const applySession = (s: Session | null) => {
      setSession(s);
      setUser(s?.user ?? null);
      setProfile(null);
      setIsAdmin(false);
      if (s?.user) void loadProfile(s.user.id);
      else { requestVersion.current++; setLoading(false); }
    };
    const { data: sub } = supabase.auth.onAuthStateChange((_event, s) => {
      // Defer data requests until the auth callback releases its session lock.
      queueMicrotask(() => { if (active.current) applySession(s); });
    });
    return () => { active.current = false; requestVersion.current++; sub.subscription.unsubscribe(); };
  }, []);

  async function refresh() {
    if (user) await loadProfile(user.id);
  }

  async function signOut() {
    await supabase.auth.signOut();
  }

  return { session, user, profile, isAdmin, loading, refresh, signOut };
}

export function xpForNextLevel(level: number) {
  return level * 100;
}
export function xpProgress(xp: number, level: number) {
  const base = (level - 1) * 100;
  const need = 100;
  const into = Math.max(0, xp - base);
  return Math.min(100, Math.round((into / need) * 100));
}
