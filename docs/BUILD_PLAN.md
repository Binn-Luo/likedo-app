# LikeDo 2.0 implementation plan

## Milestone 0: clean client foundation
- [x] Flutter source layout
- [x] Five-branch navigation shell
- [x] Guest-first root navigation
- [x] Dismissible auth dialog
- [x] Chinese/English string foundation
- [x] Supabase publishable-key configuration
- [ ] Generate Android/iOS native folders on Flutter workstation
- [ ] Run formatter, analyzer, widget tests, APK build

## Milestone 1: identity and permissions
- [ ] OAuth providers and phone auth according to selected regions
- [ ] Deep-link callback verification and resume pending protected action
- [ ] Profile bootstrap and account security
- [ ] Guest public-feed repository with anon RLS tests
- [ ] Sign-out and session refresh tests

## Milestone 2: content and social
- [ ] Mixed home feed and six channels
- [ ] Shorts playback and player controls
- [ ] Multi-media create/edit/draft pipeline using post_media
- [ ] Likes/comments/follows/bookmarks and notifications
- [ ] Reports and appeals client flows

## Milestone 3: commerce first-launch scope
- [ ] Catalog, category, search, product detail, shop
- [ ] Cart, inventory reservation, orders
- [ ] Trusted payment provider integration and verified webhooks
- [ ] Refund/after-sales state machine and ledger
- [ ] Multi-currency, tax, shipping, region restrictions

## Milestone 4: messages and live
- [ ] DMs, groups, attachments, voice/video messages
- [ ] Live provider selection, host/viewer SDK, moderation controls
- [ ] Reconnect, recording/replay, live safety operations

## Milestone 5: global safety and operations
- [ ] Age assurance and region rules
- [ ] Moderation automation and human review console
- [ ] Creator center, earnings, advertising eligibility and settlement
- [ ] Search/recommendation, communities, stories as scoped
- [ ] Audit logs, monitoring, disaster recovery and privacy workflows
