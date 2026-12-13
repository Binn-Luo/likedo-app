# Product baseline

Source of truth: LikeDo 总产品规划与开发主文档 v1.0 (2026-12-13).

Confirmed: global market; Simplified Chinese + English at launch; future locale extensibility; marketplace and payment included in first-launch scope; age-appropriate protections according to applicable regional laws; moderate labelled advertising; five bottom destinations only; guest public browsing; no separate friends graph; follows/followers/mutual follows only.

Home top channel order: All, Recommended, Following, Live, Nearby, Marketplace. Right actions: Cast, Search, Scan. Marketplace is a home channel, not a sixth tab.

Backend remains Supabase + PostgreSQL. Do not drop/recreate existing tables to clear the old client. Use additive migrations after schema, grants, RLS, triggers, functions, indexes and Storage policies have been audited. Never ship service-role credentials to a client.
