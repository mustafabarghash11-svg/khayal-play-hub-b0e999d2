import { describe, expect, test } from "bun:test";
import { hasAdminRole } from "../lib/access-rules";

describe("صلاحيات الإدارة", () => {
  test("العضو والمشرف لا يحصلان على صلاحية الأدمن", () => {
    expect(hasAdminRole([{ role: "user" }])).toBe(false);
    expect(hasAdminRole([{ role: "moderator" }])).toBe(false);
  });
  test("صلاحية الأدمن تتطلب رتبة الأدمن المسجلة", () => {
    expect(hasAdminRole([{ role: "user" }, { role: "admin" }])).toBe(true);
  });
  test("فشل تحميل الرتب لا يمنح صلاحية", () => {
    expect(hasAdminRole(null)).toBe(false);
    expect(hasAdminRole([])).toBe(false);
  });
});
