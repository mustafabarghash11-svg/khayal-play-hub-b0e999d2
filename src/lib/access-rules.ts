export function hasAdminRole(roles: readonly { role: string }[] | null | undefined): boolean {
  return roles?.some(({ role }) => role === "admin") ?? false;
}
