import { Link } from "@tanstack/react-router";
import { useAuth } from "@/hooks/useAuth";
import { Button } from "@/components/ui/button";

export function AdminAccess({ children }: { children: React.ReactNode }) {
  const { user, isAdmin, loading } = useAuth();
  if (loading) return <div dir="rtl" className="min-h-screen flex items-center justify-center bg-background text-foreground">جارٍ التحقق...</div>;
  if (!user || !isAdmin) return (
    <div dir="rtl" className="min-h-screen flex items-center justify-center bg-background text-foreground p-6">
      <div className="rounded-2xl bg-card border border-border p-8 text-center space-y-4">
        <h1 className="text-2xl font-black">لوحة التحكم للأدمن فقط</h1>
        <p className="text-muted-foreground">{user ? "حسابك لا يملك صلاحية الإدارة." : "سجّل دخولك بحساب الأدمن للوصول إلى لوحة التحكم."}</p>
        {!user && <Button asChild><Link to="/auth">تسجيل الدخول</Link></Button>}
        <Button asChild variant="outline"><Link to="/">الصفحة الرئيسية</Link></Button>
      </div>
    </div>
  );
  return <>{children}</>;
}
