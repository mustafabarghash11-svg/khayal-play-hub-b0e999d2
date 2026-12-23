# Project rules
- Keep TanStack Start in SPA mode with the deployment adapter disabled; static hosts serve dist/client/_shell.html through their SPA fallback.
- Shared site content lives in Lovable Cloud site_content; /devk edits a draft and saves explicitly so failed writes do not appear published.
- Authorize management using user_roles and database policies; reward adjustments and role changes use atomic, admin-checked database functions.
