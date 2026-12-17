# LikeDo 总产品规划与开发主文档

版本：1.0｜基准日期：2026-12-14  
用途：产品决策基准、工程实施基准、状态审计索引。

**状态口径：** 已确认 = 产品负责人已决定；数据库现状 = 在当前环境查到；代码已提交（未合并）= 仅存在于 Draft/Open PR；待开发/待验证 = 尚无充分证据。PR 存在不等于已合并，迁移文件存在不等于已部署，支付代码存在不等于可收款。

## 1. 文档规则

1. 本文档记录正式产品决定。改变核心决定时更新文档并保留记录。
2. 数据库改动前审计表、约束、索引、RLS、函数权限、触发器和 Storage 策略；采用增量迁移，不删除/重建现有表来清空旧项目。
3. 客户端只使用 publishable/anon key，不得包含 service-role/secret key。
4. 未经代码审查、CI 和真机验收不合并功能 PR；未经明确上线审批不部署生产迁移、Edge Function 或真实支付。
5. 订单支付状态只能由服务端验证的支付渠道事件驱动，客户端不能自行标记已支付。

## 2. 产品定位与市场（已确认）

LikeDo 是面向全球市场的社交内容与电商平台，整合短视频、普通视频、图文、直播、创作者互动、私信和商城。

- 全球市场；首版简体中文、英文，架构预留更多语言。
- 商城与支付系统纳入第一阶段上线范围。
- 面向不同年龄用户，按各地区适用法律法规落实未成年人保护。
- 货币、税费、物流、支付方式、商品可售范围和内容合规按地区配置。
- 关注、粉丝、互相关注构成社交关系，不另建独立好友关系体系。
- 广告适度、明确标识、频控、可反馈；私信不展示广告；创作者收益分成属于商业规划。

## 3. 信息架构与导航（已确认）

底部仅五个主导航：**首页 Home、短视频 Shorts、创作 Create、消息 Messages、我的 Profile**。

首页顶部频道顺序：**全部、推荐、关注、直播、附近、商城**。商城是首页频道，不是第六个底部 Tab。右侧投屏、搜索、扫码图标组靠右且紧凑。

附近内容需遵守定位授权和隐私最小化原则；拒绝精确定位时提供其他可用路径。页面应有加载、空、错误和重试状态，避免安全区错位、顶部/底部空白和滚动抖动。

## 4. 游客、登录注册与账户

- 游客可浏览全部五个页面和允许公开访问的内容，不得用全局 AuthGate 阻断 App。
- 登录/注册为独立可关闭弹窗，带 X；关闭后继续游客浏览。
- 发帖、点赞、评论、关注、私信、收藏、下单、支付、售后申请、卖家管理等操作需要账户。
- 触发受保护操作时才提示登录；认证成功后尽可能恢复原操作。
- 支持邮箱注册/登录、邮箱确认、Deep Link 回跳、会话恢复、退出登录。退出入口放在设置中。
- OAuth、手机号登录按地区和供应商能力分阶段接入。
- 账户删除、数据导出、会话撤销、隐私请求纳入安全验收。

## 5. 五大页面功能基准

### 首页 Home
混合内容流支持短视频、普通视频、直播、单图/多图图文、图文合集、视频合集和商品内容。支持频道切换、下拉刷新、分页/懒加载、作者信息、互动、分享和举报。推荐排序、去重、负反馈、屏蔽、搜索索引、版权检测和内容年龄分级待开发。

### Shorts
全屏沉浸式播放、上下滑切换、播放/暂停、进度、静音/音量、作者与互动入口、商品关联。需处理弱网、预加载、播放失败、内容下架和年龄限制。正式转码/分发、播放监控、推荐联动和版权治理待开发。

### Create
视频、图文/多图、纯文本、合集/系列、直播入口、草稿箱和编辑预览。上传管线需有进度、失败重试、封面、标题/描述、话题、可见性和商品关联；媒体文件需校验类型、大小、权限和安全。

### Messages
一对一私信、群聊、已读状态、系统/互动/订单通知；后续支持图片、视频、文件、语音/视频消息。只有会话成员可读写；发送者身份必须来自认证身份。游客不可读写私信。拉黑、举报、频控、骚扰防护和未成年人私信限制待补齐。私信不展示广告。

### Profile
头像、昵称、简介、关注/粉丝/互相关注、作品、私密内容、喜欢、收藏、商城/卖家入口和设置。已确认：**作品、私密、喜欢、收藏合并在页面下方“我的作品”区域**，不拆成顶部四个独立主入口。退出登录在设置中。

## 6. 商城与交易（第一阶段范围）

商品分类/搜索/详情、店铺、SKU、购物车、地址、库存、订单、多卖家履约/物流、售后、多币种和地区规则属于首发范围。

交易安全要求：
- 价格、税费、运费、折扣和订单总额由可信服务端计算。
- 结账/库存预留具备事务锁、幂等键、防超卖和过期释放。
- 支付回调验证签名、事件唯一性、金额、币种、订单和支付对象关联。
- 处理重复、延迟、乱序事件，不允许旧失败事件覆盖已成功状态。
- 退款金额由服务端订单明细计算，防重复和超数量。
- 不存储敏感银行卡数据；遵守支付渠道托管组件与 PCI 责任边界。
- 资金账本、卖家结算、平台佣金、退款、拒付、准备金和负余额处理需单独审计。
- 使用 ISO 4217 币种代码及对应小数精度，不假设所有币种均为两位小数。
- 缺少可信税费/运费配置时，不得伪造最终报价。

## 7. 支付渠道与 Airwallex

已知商户主体为**中国大陆公司**。Airwallex 是待资格确认候选，不是已批准或已接通的生产渠道。普通商户收款、平台型业务资格、Payments for Platforms、卖家入驻、分账、跨境结算和大陆人民币出金是不同审批事项，不能互相推定。

必须取得书面确认：平台主体资格、平台支付产品模式、消费者国家/支付方式/币种、卖家主体和地区、分账与资金归属、退款/拒付责任、准备金、中国大陆人民币出金用途和凭证要求、UGC/直播/数字商品/订阅/创作者变现可接受性、Sandbox 和生产开通流程。

当前边界：
- provider-neutral payment ledger / payment intent 代码在未合并 PR 链路中。
- Airwallex Webhook 验签适配器已提交代码，但未部署，未完成端到端沙盒测试。
- 没有证据证明已创建 Airwallex PaymentIntent、实际扣款、真实退款或启用生产支付。
- 生产支付必须等书面资格确认、沙盒验证、财务/法务、风控和上线审批全部通过。

## 8. 广告、创作者与直播

广告明确标识、适度展示、频控、用户偏好/反馈；私信不展示广告。广告主审核、地区/年龄定向、敏感类别限制、计费归因、无效流量识别、创作者分成比例、结算周期、税务与提现规则待规划。

直播包括主播开播、观众观看、互动、重连、回放、审核和紧急下播。直播 SDK/服务商、地区可用性、成本、数据驻留和审核工具尚未选型，不宣称直播链路已完成。

## 9. 未成年人保护与内容治理

按地区法规配置年龄门槛/年龄保障、隐私默认值、广告限制、私信限制、直播权限、购买能力和监护人流程。治理能力包括举报、审核队列、审核动作、申诉、下架/限流、版权投诉、垃圾信息/诈骗/骚扰/危险内容和非法商品处理。自动化审核、人审后台、申诉 SLA、儿童安全事件流程、地区法规矩阵和透明度报告待开发。

## 10. 技术架构基线

- 客户端：Flutter/Dart，按 feature 拆分；路由集中管理；身份状态可观察；中英文通过统一资源本地化。
- 后端：Supabase Auth、PostgreSQL/RLS、Storage、Edge Functions、按需 Realtime。
- SECURITY DEFINER 函数审查 search_path、执行权限、输入校验和数据所有权。
- Storage bucket public/private 与对象策略一致；私密媒体不能误公开。
- Webhook 验签使用原始请求体，并验证重放、幂等、事件顺序、金额和币种。

## 11. Supabase 实际状态快照（2026-12-14，只读核查）

### 项目与迁移
项目 fjrqkucfylfxmsyvvfvq（Likedo），区域 ap-northeast-2，状态 ACTIVE_HEALTHY，PostgreSQL 17.12。本次查询到迁移登记 **34 条**。

### public 表与 RLS
本次查询到 26 张 public 表，全部 rowsecurity=true：
bookmarks、cart_items、comments、content_reports、conversation_members、conversations、customer_addresses、follows、messages、moderation_actions、moderation_appeals、moderation_review_queue、notifications、order_items、order_return_requests、order_shipments、orders、payment_transactions、post_likes、post_media、posts、product_categories、product_variants、products、profiles、refund_records。

已查到的策略方向包括：游客读取公开 profile/帖子评论/媒体；关注者可见内容按 follows 关系判断；消息按会话成员限制；订单、地址、支付、售后按买家/卖家身份限制；Storage 按 bucket 与对象路径限制。

**重要限制：** RLS 开启不代表每条策略已通过 anon/authenticated/service_role 正反向测试，仍需逐表验证 SELECT/INSERT/UPDATE/DELETE、跨用户越权和 Storage 对象访问。

### Storage bucket 快照

| Bucket | Public | 大小限制 | MIME 限制 |
|---|---:|---:|---|
| avatars | 是 | 未设置 | 未设置 |
| post-media | 否 | 未设置 | 未设置 |
| product-media | 是 | 10 MiB | JPEG、PNG、WebP |

头像和商品媒体当前为公开 bucket；帖子媒体为私有 bucket。需进一步验证上传大小/MIME、签名 URL、视频媒体类型、恶意文件检查和转码策略。

### 高权限函数观察
部分业务 SECURITY DEFINER 函数采用空 search_path；本次目录查询发现以下函数使用 search_path=public, pg_temp，应优先复核：
- checkout_create_orders
- customer_cancel_checkout_order
- customer_request_refund
- release_expired_checkout_reservations

本次没有完整审阅这些函数体、调用链和可利用性，不能据此断言存在漏洞。后续应确认 schema 限定、执行角色、身份参数来源、输入校验和锁顺序。

### 本次未覆盖
所有 RLS 策略的角色矩阵测试；全部 SECURITY DEFINER 函数体审计；Storage API 实测；Auth 邮件/SMTP/Redirect URL/密码策略/MFA/账户删除；Edge Function 部署版本/密钥/日志；备份恢复、速率限制和监控。

**结论：** 数据库已有社交、消息、商城和售后基础对象，且 26 张 public 表均启用 RLS；但不能称为“全面安全审计通过”。上线前仍需策略测试和高权限函数审计。

## 12. 仓库与实现状态（2026-12-14）

仓库：私有 Binn-Luo/likedo-app，默认分支 main。main 当前 docs/ 有 PRODUCT_BASELINE.md、BUILD_PLAN.md、LOCAL_INSTALL_NOTES.md；Flutter 基础结构包含路由、认证服务、语言/主题和五个页面入口。

以下功能 PR 为 Draft/Open、未合并；只代表候选代码，不代表 main 已包含：

| PR | 范围 | 状态说明 |
|---:|---|---|
| #1 | Auth and safety | 认证状态、退出入口、验证反馈、回调 scheme、CI |
| #2 | Home feed | 首页内容流候选实现 |
| #3 | Shorts player | 短视频播放器候选实现 |
| #4 | Create/publish | 创作发布候选实现 |
| #5 | Notifications | 通知候选实现 |
| #6 | DMs/groups | 私信/群聊候选实现 |
| #7 | Profile | 个人页候选实现 |
| #8 | Commerce catalog/cart | 商品目录/购物车候选实现 |
| #9 | Checkout/order reservations | 结账、库存预留/过期释放、履约基础；无实际扣款 |
| #10 | Refund foundation | 退款账本/请求基础；无支付渠道真实退款 |
| #12 | After-sales workflow | 售后申请基础；Edge Function 曾部署 v2，仍需核验 |
| #13 | After-sales quantity guard | 售后累计数量保护 |
| #14 | Payment provider event ledger | 渠道无关支付事件账本、金额/币种/幂等和防乱序 |
| #15 | Payment intent foundation | 服务端支付意图；无渠道时 payment_ready=false |
| #16 | Server-side order pricing | 最终报价、税类/税费/运费配置模型；缺配置失败关闭 |
| #17 | Checkout pricing UI | 结账界面接入服务端最终报价 |
| #18 | Payment intent ↔ transaction link | 支付意图与交易关联、币种精度格式化 |
| #19 | Airwallex Mainland China readiness | 中国大陆主体资格核查文档，不代表批准 |
| #20 | Airwallex webhook verification | Webhook HMAC 验签适配器代码，未部署/未完成沙盒端到端验证 |

PR #11 为重复项，已关闭。支付 PR 依赖链：#18 → #19 → #20（上游还包括 #14–#17）；合并前按依赖顺序审查。PR #20 当前 head 为 2703c0302ede6d0b2790d69dfd3ab37f80190e27，base 为 PR #19 分支；PR #19 base 为 PR #18 分支。

CI 必须按 PR 最新 head SHA 核验。历史 run 通过不代表新提交通过；未读取到最新 job 完整状态时标记“待核验”。Flutter Analyze 不能代替 Edge Function Deno 类型检查/测试。

## 13. 主要风险与阻塞

1. 多个功能仍在 Draft/Open PR，尚未进入 main。
2. 中国大陆主体的全球 Marketplace、分账、卖家入驻和人民币出金资格未获书面确认。
3. Airwallex PaymentIntent 创建、支付对象/交易账本关联、沙盒扣款、Webhook 和退款尚未端到端验证。
4. 服务端最终报价依赖可信币种、税类、税费和运费配置；不能使用虚构默认值。
5. RLS 仅完成目录级初查，需角色矩阵和跨用户越权测试。
6. 高权限函数 search_path 需要函数体/ACL/身份参数/调用链复核。
7. 媒体上传限制、视频处理、私密对象访问和 CDN 策略待完善。
8. 全球年龄、隐私、消费者保护、税务、支付和卖家资质需地区化合规矩阵。
9. 直播、创作者结算服务商尚未选型。
10. Android/iOS 真机验收未完成。

## 14. 推荐开发顺序与验收

### A. 主干整合
逐个审查 PR #1–#8 和依赖关系；游客浏览五页面、关闭登录弹窗、受保护动作触发登录、邮箱验证/Deep Link/退出/会话恢复均需 CI 与真机验收。

### B. 社交内容闭环
完成首页频道/分页/刷新、Shorts、创作、Profile、通知、关注、点赞、评论、收藏；补齐 RLS 角色矩阵、Storage 私密媒体、举报/审核/申诉流程。

### C. 商城支付闭环
完成商品/SKU/库存、购物车、地址、订单预留、服务端最终报价；在 Sandbox 打通 PaymentIntent、交易账本、Webhook、订单状态和退款/售后。测试重复/乱序回调、金额币种不匹配、预留过期、重复下单、退款超量。资格与审批未完成前不启用生产支付。

### D. 消息、直播和创作者
补齐附件、拉黑/举报、未成年人消息限制；选型直播服务商；实现创作者收益账本、分成、税务和合规结算。

### E. 全球化与规模化
地区规则中心、语言/时区/货币、年龄和隐私规则、搜索/推荐、监控、性能、CDN、灾备和数据导出/删除。

每阶段发布门槛：代码审查、迁移审查、CI、权限测试、边界测试、监控、真机验收。资金相关额外要求 Sandbox 证据、财务对账和法务/渠道书面批准。

## 15. 后续待规划
用户屏蔽/拉黑和“不感兴趣”；搜索/话题/趋势；创作者中心/收益/提现/税务；广告主后台与结算；商品评价/优惠券/促销/物流/争议；客服工单/退款仲裁/卖家绩效；多地区数据驻留/隐私请求/透明度报告；社区/故事等内容形态是否首发需单独评审。

## 16. 维护要求与变更记录

每次功能或数据库变更后，更新功能状态、PR/分支/commit SHA、最新 CI、迁移部署环境、自动化/沙盒/真机证据和未解决风险。

| 日期 | 版本 | 变更 |
|---|---|---|
| 2026-12-14 | 1.0 | 汇总正式产品决定、仓库 PR 状态和 Supabase 只读审计快照；区分规划、代码提交、部署与上线。 |

本文档是产品与工程统一索引，不替代代码、迁移、法律意见、支付合同或完整安全审计报告。


## 17. Supabase 安全审计补充（2026-12-14，只读）

本节为第二轮只读目录/权限审计结果，不代表已修复或已完成攻击模拟。

### 已核实的正向结果
- 四个交易 SECURITY DEFINER RPC（checkout_create_orders、customer_cancel_checkout_order、customer_request_refund、release_expired_checkout_reservations）没有授予 anon/authenticated 执行权限；当前仅 service_role 可执行。
- 对应 Edge Function（checkout-create-order、checkout-cancel-order、customer-request-refund）先用 publishable key 调用 auth.getUser(token)，再从已验证用户对象取得 user.id 作为 p_customer_id，而不是信任客户端 body 中的用户 ID。
- moderation_review_queue 没有任何 RLS policy，但表级 SELECT/INSERT 权限只授予 postgres/service_role；anon/authenticated 均无 SELECT/INSERT。当前表现符合后台队列仅服务端访问的设计，不应为了消除 Advisor 提示而给普通用户添加策略。
- private schema 的高权限函数均设置空 search_path；会话成员相关函数通过 auth.uid() 做成员判断。
- 当前 public schema 没有普通 view/materialized view 需要额外检查 security_invoker 的结果。

### 需要修复/评估的权限硬化问题
目录查询发现以下现存 public 表向 anon 和/或 authenticated 授予了不必要的表级权限：
- anon：post_media、product_categories、product_variants、products 存在 TRUNCATE、TRIGGER、REFERENCES 权限；另有多张表带 MAINTAIN 权限。
- authenticated：cart_items、customer_addresses、post_media、product_categories、product_variants、products 存在 TRUNCATE、TRIGGER、REFERENCES 权限；另有多张表带 MAINTAIN 权限。
- 这些权限由 postgres 授予，且不是可授予给其他角色的 grant option。RLS 不控制 TRUNCATE、TRIGGER、REFERENCES 这类表级权限；虽然 Supabase Data API 不提供任意 SQL/DDL 执行接口，当前查询也没有证明这些权限已被利用，但不符合最小权限原则，应通过经审查的迁移撤销，并回归验证正常 SELECT/INSERT/UPDATE/DELETE 不受影响。
- 当前有效 default privileges 显示：supabase_admin 在 public schema 新建表时默认向 anon/authenticated 授予完整表权限（包括 TRUNCATE/REFERENCES/TRIGGER）；postgres 的 public 表 default ACL 也默认授予 anon/authenticated D/TRIGGER/REFERENCES。需要确认后续迁移实际对象 owner，并收紧对应 owner 的默认权限，避免未来新表继续继承多余权限。
- 不应盲目对所有表执行 REVOKE ALL：公开读取、用户 CRUD 和 service_role 工作流所需权限必须按表保留。修复应仅撤销多余的 TRUNCATE、TRIGGER、REFERENCES，并审查未来默认 ACL。

### Supabase Advisor
- INFO：moderation_review_queue RLS enabled but no policy。结合其表级权限只授予 postgres/service_role，暂按预期后台专用表记录；需要确认后台处理 Edge Function/worker 的实际调用方式。
- WARN：Auth leaked password protection disabled。建议在 Dashboard/Auth 设置中启用并验证，不在本轮擅自更改生产 Auth 配置。
- 本轮没有对 Auth 密码策略做设置修改。

### 需要进一步验证
1. 用真实 anon 与两名不同 authenticated 测试账户验证 public 内容可读、私密/关注者内容不可越权读取；验证用户不能读写他人购物车、地址、订单、支付、退款、消息。
2. 验证 Storage 对 post-media 的公开/关注者/私密访问边界和签名 URL；测试上传/替换/删除。
3. 审查 private.can_read_post_media 的 Storage policy 调用方式、对象路径唯一性和旧媒体 URL 兼容性。
4. 检查所有 SECURITY DEFINER 触发器函数的 owner、执行权限、触发器绑定和函数体；本轮已确认交易函数仅 service_role 可执行，private 会话函数使用 auth.uid()。
5. 收紧 public 表多余 ACL 和 default privileges 后，重新运行 Advisor、权限目录查询及正常业务回归。
6. 在测试环境进行 anon/authenticated/service_role 权限矩阵测试；不以 SQL 目录检查替代真实 API 请求验证。

### 审计边界
本轮只读检查 PostgreSQL 函数定义、ACL、RLS policy、表列、schema 权限、default ACL、views 和 Supabase Security Advisor。没有执行 DDL、REVOKE/GRANT、Auth 配置更改、数据写入、生产迁移或 Edge Function 部署。


### Storage policy 目录补充
- avatars bucket：公开读取策略限定 bucket_id=avatars；上传、更新、删除按对象路径第一段等于 auth.uid() 限制。
- post-media bucket：anon 与 authenticated 的读取策略均调用 private.can_read_post_media(name)；authenticated 另有 owner-folder 读取策略；上传/更新/删除按用户目录限制。
- product-media bucket：上传/更新/删除按对象路径第一段等于 auth.uid() 限制。bucket 为 public，因此对象读取为公开可访问；不可将该 bucket 用于私密商品/卖家文件。
- 这些是策略表达式目录检查，尚未用真实匿名/跨账户请求验证 CDN 缓存、签名 URL、路径碰撞、文件覆盖和删除行为。

### PostgreSQL 17 MAINTAIN 权限补充
额外查询确认，anon 与 authenticated 对多张 public 表拥有 MAINTAIN 权限（例如 bookmarks、comments、follows、messages、posts、profiles 等）。MAINTAIN 是 PostgreSQL 17 的表级维护权限，不等同于 SELECT/UPDATE；当前 Supabase Data API 并不提供任意 SQL 接口，因此目录结果本身不能证明外部用户可直接执行维护命令。但它仍是多余权限，应纳入最小权限 ACL 清理与 default privileges 收紧范围。

## 18. Supabase ACL 修复方案校正（2026-12-14）

本节根据本轮重新读取的生产目录结果及 Supabase 官方知识库说明补充。它是修复设计，不代表已执行。

### 本轮重新核对的现状
- 项目仍为 ACTIVE_HEALTHY，PostgreSQL 17.12。
- 本轮查询到的 public 业务表 owner 均为 postgres。
- anon/authenticated 的现存表级多余权限仍包括 MAINTAIN；部分表另有 TRUNCATE、TRIGGER、REFERENCES。具体对象以执行迁移前重新查询的 ACL 快照为准。
- postgres 在 public schema 的 table default ACL 当前仍向 anon/authenticated 默认授予 MAINTAIN、REFERENCES、TRIGGER、TRUNCATE。
- supabase_admin 的 public table default ACL 另含 SELECT、INSERT、UPDATE、DELETE 及上述额外权限。

### 重要方案修正：supabase_admin default ACL
Supabase 官方知识库说明：托管 Supabase 项目中，通常不能修改 supabase_admin 在 public schema 的 default privileges；直接 ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin 可能返回 permission denied。不要在迁移中尝试修改该角色的默认 ACL，也不要将其作为本次修复的前置条件。

本项目应采取以下可控路径：
1. 对当前已存在、owner 为 postgres 的 public 表，仅撤销 anon/authenticated 不需要的 MAINTAIN、TRUNCATE、TRIGGER、REFERENCES；保留业务需要的 SELECT/INSERT/UPDATE/DELETE，不执行 REVOKE ALL。
2. 对 postgres 自己创建的未来 public 表，收紧 postgres 的 schema-scoped default privileges，撤销上述四项额外权限；执行前再次确认迁移实际执行角色确为 postgres。
3. 不要让日常 schema migration 以 supabase_admin 身份创建新的 public 业务表。若平台工具确实以 supabase_admin 创建对象，则在同一迁移事务中对新表显式撤销 anon/authenticated 的额外权限，并单独审查需要保留的 CRUD 授权。
4. 不要假设 default ACL 会自动改变现有对象；现存表 ACL 与未来对象 default ACL 必须分别处理。
5. 对每个新建表继续显式核验 Data API 暴露需求与 RLS。权限收紧不能误删业务所需 CRUD 授权。

### 迁移与验证门槛
- 必须先在具备 Supabase CLI 的仓库工作区执行 CLI 帮助/版本检查，并按项目 skill 使用 supabase migration new 创建迁移；当前助手容器未检测到 Supabase CLI，也没有仓库 checkout，因此本轮没有伪造迁移文件或绕过 CLI 生成要求。
- 迁移 SQL 应按实际对象 owner 生成最小范围 REVOKE；不要对所有表 REVOKE ALL。
- 在隔离测试环境应用后，验证 anon/authenticated 对现存表和新建表均不再拥有 MAINTAIN、TRUNCATE、TRIGGER、REFERENCES；同时验证 SELECT/INSERT/UPDATE/DELETE 业务路径仍符合各表 RLS 设计。
- 重新读取 pg_class.relacl、pg_default_acl、has_table_privilege，并运行 Security Advisor；另用真实 anon 与两名 authenticated 测试用户做 API 正反向权限矩阵测试。
- 生产迁移必须等 PR 审查、测试证据和明确上线审批通过后再执行。

### 官方参考
- Supabase KB：Can't change the default privileges of supabase_admin in the public schema（说明 supabase_admin 默认 ACL 的托管限制及可控替代路径）。
- Supabase CLI v3 breaking change（2026-11-04）：数据库命令默认面向 local stack；托管项目变更要求显式确认，不能把 CLI 命令的默认目标假定为 production。
- PostgreSQL 17：MAINTAIN 是独立表级权限；表 owner 与 default privileges 决定对象权限初始状态。

## 19. ACL 实际权限矩阵复核（2026-12-14，二次只读查询）

本节补充精确到表的 has_table_privilege 结果。它比单纯读取 relacl 更接近角色的有效权限判断。未执行任何修改。

### 迁移历史发现
Supabase 当前迁移登记共 34 条，其中已登记版本 `20261212094245`，名称为 `remove_unneeded_public_table_privileges`。这说明项目迁移历史中已有一条同名权限清理迁移；但当前数据库仍存在下述多余权限。因此不能不看旧迁移内容就重复执行相同方案。本轮随后已直接读取 supabase_migrations.schema_migrations 中保存的 statements，原文与残留原因见第 20 节。

### 当前有效权限矩阵
本次对 26 张 public 表逐一调用 `has_table_privilege`。全部表 owner 均为 postgres。

**anon 与 authenticated 均仍拥有 MAINTAIN：**
- bookmarks
- comments
- content_reports
- conversation_members
- conversations
- follows
- messages
- moderation_appeals
- notifications
- post_likes
- post_media
- posts
- product_categories
- product_variants
- products
- profiles

**仅 authenticated 仍拥有 MAINTAIN：**
- cart_items
- customer_addresses

**anon/authenticated 均未拥有 MAINTAIN：**
- moderation_actions
- moderation_review_queue
- order_items
- order_return_requests
- order_shipments
- orders
- payment_transactions
- refund_records

**TRUNCATE、TRIGGER、REFERENCES 仍然存在的表：**
- post_media：anon 与 authenticated 均有三项权限。
- product_categories：anon 与 authenticated 均有三项权限。
- product_variants：anon 与 authenticated 均有三项权限。
- products：anon 与 authenticated 均有三项权限。
- cart_items：仅 authenticated 有三项权限。
- customer_addresses：仅 authenticated 有三项权限。
- 其余 20 张表：本次查询中 anon/authenticated 均没有这三项权限。

### 与 default ACL 的关系
- postgres 在 public schema 的 table default ACL 仍会向 anon/authenticated 授予 MAINTAIN、REFERENCES、TRIGGER、TRUNCATE。
- supabase_admin 的 public table default ACL 仍包含上述额外权限，并包含 SELECT/INSERT/UPDATE/DELETE 等 CRUD 授权。
- Supabase 托管环境对 supabase_admin default ACL 有平台限制；不得在普通迁移中尝试修改其默认权限。现存表 ACL、postgres 创建对象的 default ACL、supabase_admin 创建对象的默认 ACL 是三个不同层面，必须分别处理。
- 当前 26 张表 owner 均为 postgres；这不自动证明未来每条迁移都以 postgres 身份创建对象。新建对象后必须核验实际 owner 与有效 ACL。

### 下一步必须先做的核查
1. 已从数据库迁移历史读取旧迁移原始 SQL；结合第 20 节确认其未覆盖 MAINTAIN，且后续新表重新继承了三项默认权限。
2. 按第 20 节收敛为现存表 ACL + postgres default ACL 两部分的增量修复，不盲目重复旧迁移。
3. 核验 postgres default ACL 的撤权可行性、迁移执行身份，以及迁移之后新表的实际 owner/ACL。
4. 在隔离测试环境验证所有 26 张表的 MAINTAIN/TRUNCATE/TRIGGER/REFERENCES 均不再授予 anon/authenticated，同时保留预期 CRUD 和 RLS 行为。
5. 在 CLI 工作区和隔离测试环境准备完成前，不创建未经 CLI 生成的迁移、不执行生产 REVOKE/ALTER DEFAULT PRIVILEGES。

### 审计边界
本次仅调用 Supabase migration inventory 与只读 SQL 查询；没有运行 DDL、REVOKE/GRANT、数据写入、Auth 配置更改、生产迁移或 Edge Function 部署。

## 20. 旧权限迁移源码与残留原因已定位（2026-12-14，只读）

本轮直接读取了生产数据库的 `supabase_migrations.schema_migrations` 记录，取得旧迁移实际保存的 SQL。此前“尚未找到旧迁移源码”的状态现已更新。

### 旧迁移原文
- version：`20261212094245`
- name：`remove_unneeded_public_table_privileges`
- created_by：数据库迁移记录中的执行者标识
- statements 中只有以下语句：

```sql
REVOKE REFERENCES, TRIGGER, TRUNCATE
ON ALL TABLES IN SCHEMA public
FROM anon, authenticated;
```

- rollback：NULL。

### 为什么当前仍有权限
1. 旧迁移没有撤销 PostgreSQL 17 的 MAINTAIN，因此现有表仍出现 MAINTAIN。
2. 旧迁移版本早于后续新增业务表。当前迁移登记显示，post_media、商品目录/商品 SKU、cart_items、customer_addresses 等对象是在旧撤权迁移之后创建的。
3. postgres 的 public table default ACL 仍向 anon/authenticated 授予 MAINTAIN、REFERENCES、TRIGGER、TRUNCATE。后续由 postgres 创建的新表会再次获得这些权限。
4. 当前 ACL 明细显示残留授权 grantor 为 postgres；本轮没有发现这些残留表级授权来自 supabase_admin。supabase_admin 的 default ACL 仍是单独的平台默认限制问题。

因此，残留权限并不意味着旧迁移完全没有生效；它执行过一次全表撤权，但之后的新表默认权限重新引入了其中三项，MAINTAIN 则从未被旧迁移覆盖。

### 修复方案现在可以精确收敛
- 现存对象：在下一条增量迁移中，对 public schema 当前所有表撤销 anon/authenticated 的 MAINTAIN、REFERENCES、TRIGGER、TRUNCATE；这不会撤销 SELECT/INSERT/UPDATE/DELETE。
- postgres 默认权限：在确认迁移实际以 postgres 角色执行、并验证权限归属后，收紧 postgres 在 public schema 的 table default ACL，撤销同样四项，防止之后由 postgres 创建的表重新继承。
- supabase_admin：不尝试修改其受托管平台限制的 default ACL。若未来有对象确实由 supabase_admin 创建，必须单独检查该对象的 ACL，并在受支持的迁移流程中做对象级最小权限修复；不得假定 postgres default ACL 能覆盖 supabase_admin 创建的对象。
- 新迁移仍需在仓库 CLI 工作区按项目 skill 生成，先做差异审查和测试；当前没有 CLI/checkout，故尚未创建或应用。

### 当前状态
旧迁移 SQL 已从数据库迁移历史中读取；残留权限的两个原因（遗漏 MAINTAIN、旧迁移后新表继承默认 ACL）已获得数据库证据支持。生产库仍未修改。



## 21. RLS 策略与表级/列级权限交叉核验校正（2026-12-14，只读）

本节更正此前仅按 `has_table_privilege` 表级权限作出的初步判断。PostgreSQL 允许通过列级 GRANT 授权 SELECT/INSERT/UPDATE；表级权限为 false 不代表对应列不可访问。必须结合 `information_schema.column_privileges`、RLS policy 和真实 API 测试判断。

### profiles：游客读取权限实际存在，不是已确认故障

- `guest_read_public_profiles` policy：`SELECT TO anon USING (true)`。
- anon 没有整表 SELECT，但 `information_schema.column_privileges` 确认 anon 对 profiles 的七个现存列均有 SELECT：id、username、display_name、avatar_url、bio、created_at、updated_at。
- profiles 当前仅有以上七列；本轮没有发现 email、手机号等认证联系字段。
- 因此此前“游客无法读取 profiles”的结论撤回。当前目录权限与公开资料读取策略相匹配。仍需通过真实 anon Data API 请求验证端到端查询、字段选择和分页行为。

### moderation_actions：列级读取授权与策略相匹配

- authenticated 没有整表 SELECT，但历史迁移 `allow_users_to_read_own_moderation_actions` 对 id、target_type、target_id、action_type、reason_code、reason_details、starts_at、ends_at、created_at 授予列级 SELECT。
- 当前 SELECT RLS policy 仅允许用户读取针对本人账户、本人帖子或本人评论的 moderation action。
- 该策略表达式使用的列均在列级 SELECT 授权范围内。
- 因此此前“moderation_actions 缺少 SELECT 表权限导致用户无法读取”的结论撤回。当前设计是有意采用列级最小权限，而非整表授权。

### moderation_appeals：策略引用 moderation_actions 的权限基础已具备

- authenticated 对 moderation_appeals 具有表级 SELECT、INSERT 权限；列级权限目录也显示相关列具备 SELECT/INSERT。
- INSERT policy 的 EXISTS 子查询引用 moderation_actions 的 id、target_type、target_id；这三个字段均包含在 authenticated 的列级 SELECT 授权中。
- moderation_actions 的 RLS SELECT policy 会继续限制子查询可见行。因此目录证据没有显示这里存在确定的权限缺口。
- 仍需在测试环境验证正常申诉成功、不能为他人内容申诉、不能伪造 appellant_id，以及无对应 moderation action 时被拒绝。

### 修正后的结论

本轮没有确认 profiles 或 moderation_actions 存在表级/列级权限缺口。上一版关于这两处“需要修复”的判断属于只检查表级权限造成的误报，现正式撤回。**不要为这两处额外增加整表 SELECT GRANT，也不要放宽 RLS。**

### 下一步验证

1. 用真实 anon key 请求 profiles，验证公开字段可读。
2. 用两名 authenticated 测试用户验证 moderation_actions 只能读取与本人账户/内容相关的行。
3. 验证 moderation_appeals 正常申诉和跨用户负向场景。
4. 继续处理已确认的多余 MAINTAIN、TRUNCATE、TRIGGER、REFERENCES ACL；该问题与本节列级权限校正无关。

### 审计边界

本节依据数据库 RLS policy、information_schema.column_privileges、profiles 列定义和已登记迁移 SQL 作出。没有执行数据写入、GRANT/REVOKE、DDL、生产迁移或 API 写操作。真实 anon/authenticated API 正反向测试仍待执行。



## 22. UPDATE RLS 策略完整性检查（2026-12-14，只读）

本轮对 public schema 全部 UPDATE policies 进行目录级检查，并核对是否存在同角色可适用的 SELECT policy，以及 UPDATE policy 是否同时定义 USING 与 WITH CHECK。

### 检查结果

当前发现 8 条 UPDATE policy，均为 authenticated：

| 表 | UPDATE policy | SELECT policy | WITH CHECK |
|---|---|---|---|
| cart_items | users update own cart | 有 | 有 |
| customer_addresses | users update own delivery addresses | 有 | 有 |
| notifications | recipients update notifications | 有 | 有 |
| post_media | users update media for own posts | 有 | 有 |
| posts | users update own posts | 有 | 有 |
| product_variants | sellers update own variants | 有 | 有 |
| products | sellers update own products | 有 | 有 |
| profiles | users update own profile | 有 | 有 |

### 所有权与字段边界观察

- profiles 更新策略限定 id = auth.uid()；列级 UPDATE 仅授予 avatar_url、bio、display_name、updated_at、username，不授予 id。
- posts 更新策略限定 author_id = auth.uid()；列级 UPDATE 未授予 author_id、id、like_count、comment_count。
- post_media 更新策略同时检查 owner_id 与关联 posts.author_id，更新后的 WITH CHECK 保持相同归属条件。
- products 与 product_variants 更新策略通过 seller_id 及其所属 product 关系限制卖家。
- cart_items 更新后的 WITH CHECK 要求 user_id 仍为当前用户，并检查商品状态、SKU 与库存条件。
- customer_addresses 更新后的 WITH CHECK 要求 user_id 仍为当前用户。
- notifications 更新后的 WITH CHECK 要求 recipient_id 仍为当前用户。

### 结论与限制

目录检查没有发现这 8 条 UPDATE policy 缺少 WITH CHECK，或缺少同角色 SELECT policy 的情况。这是正向静态检查，不等同于 API 实测；仍需用两名 authenticated 测试用户验证跨账户修改、身份字段篡改、商品库存边界和媒体归属变更均被正确拒绝。

本轮没有执行 UPDATE/INSERT/DELETE 数据操作，没有修改 RLS、GRANT/REVOKE、DDL 或生产设置。


## 23. INSERT/DELETE RLS 策略检查（2026-12-14，只读）

本轮读取 public schema 的 INSERT/DELETE policies，并核对 authenticated 是否具备相应表级操作权限、anon 是否被拒绝。

### 检查结果

- 共发现 22 条 INSERT/DELETE policies，覆盖 bookmarks、cart_items、comments、content_reports、customer_addresses、follows、messages、moderation_appeals、post_likes、post_media、posts、product_variants、products、profiles。
- 所有 INSERT policy 均定义 WITH CHECK；所有 DELETE policy 均定义 USING。
- 所有对应 authenticated 角色均具备相应表级 INSERT/DELETE 权限。
- 本次列出的所有操作表，anon 均不具备相应表级 INSERT/DELETE 权限。
- 策略普遍将创建/删除身份绑定到 auth.uid()；帖子评论、点赞、收藏、媒体和商品操作还会校验目标内容可见性或所有权；私信发送校验 sender_id 与会话成员身份；商品 SKU 操作通过所属商品 seller_id 校验卖家身份。
- products 的 DELETE policy 仅允许卖家删除 draft 状态商品；不允许通过此策略直接删除已发布商品。

### follows 自关注约束

follows 表同时存在以下两个等价 CHECK 约束：
- follows_check：follower_id <> following_id
- follows_no_self_follow：follower_id <> following_id

因此即使 INSERT policy 本身只校验 follower_id = auth.uid()，数据库约束仍会拒绝用户关注自己。两个约束表达式重复，属于可在未来整理的冗余，不构成当前权限绕过；清理前需检查迁移历史和依赖，避免无必要生产 DDL。

### 结论与限制

目录检查未发现本轮覆盖的 INSERT policy 缺少 WITH CHECK、DELETE policy 缺少 USING，或 anon 获得这些业务表 INSERT/DELETE 表级权限的情况。静态策略核验不能代替真实 API 测试，仍需验证跨账户篡改身份字段、不可见内容互动、非成员发送私信、卖家越权操作等负向场景。

本轮仅执行 SELECT 目录查询；未写入数据、未执行 DDL、未修改 RLS 或 GRANT/REVOKE。


## 24. SECURITY DEFINER 函数体与执行权限复核（2026-12-14，只读）

本轮继续核对 public/private schema 中 SECURITY DEFINER 函数的函数体、owner、search_path、有效 EXECUTE 权限及触发器绑定。只读查询，没有调用这些业务函数或执行数据写入。

### 交易函数

以下四个交易函数均由 postgres 持有，当前 EXECUTE 仅授予 postgres 与 service_role，anon/authenticated 没有执行权限：

- checkout_create_orders(uuid, uuid, text)
- customer_cancel_checkout_order(uuid, uuid)
- customer_request_refund(uuid, uuid, uuid, numeric, text, text)
- release_expired_checkout_reservations()

函数均为 SECURITY DEFINER，search_path 设置为 public, pg_temp。其 SQL 对业务表采用 public. 显式 schema 限定。此前已核对的三个 Edge Function 会先通过 auth.getUser(token) 验证请求令牌，再从已验证用户对象取得 customer ID；这降低了客户端伪造 customer ID 的风险，但仍须在测试环境验证 Edge Function 与数据库函数之间的身份传递、错误处理、幂等、库存锁和金额边界。checkout_create_orders 的完整函数体及全部调用路径仍需单独逐段审阅，不能仅凭目录检查判定交易安全。

### private schema 函数

本轮读取到以下 SECURITY DEFINER 函数，均由 postgres 持有并设置空 search_path：

- private.can_read_post_media(text)：按帖子作者、public 可见性或关注关系判断 post-media 对象是否可读；被 Storage 的 anon/authenticated SELECT policy 调用。
- private.is_conversation_member(uuid)：使用 auth.uid() 检查当前用户是否为会话成员。
- private.create_group_conversation(uuid[], text)：要求已登录；限制群标题长度和群成员数量；创建者由 auth.uid() 确定。
- private.find_or_create_direct_conversation(uuid)：要求已登录；拒绝空接收人和给自己发消息；使用事务 advisory lock 避免重复创建双人会话。
- private.mark_conversation_read(uuid)：要求已登录，并先验证当前用户为会话成员，再更新该会话中他人发来的未读消息。
- private.get_profile_social_stats(uuid)：返回公开帖子/点赞/关注统计及基于 auth.uid() 的关系状态。

目录权限显示 anon 与 authenticated 均有 private schema 的 USAGE；其中 can_read_post_media 与 get_profile_social_stats 授予 anon/authenticated EXECUTE，其他会话函数仅授予 authenticated EXECUTE。当前数据库查询未取得 PostgREST 实际 exposed schemas 配置（pgrst.db_schemas 未从数据库设置中读到），因此**不能据此断言 private 函数可通过 REST RPC 直接访问，也不能断言其不可访问**。必须在 Supabase Dashboard 的 Data API exposed schemas 配置中确认 private 未被暴露；如 private 被暴露，应逐个评估 RPC 是否有必要对相应角色开放，并保留 Storage policy 所需的最小执行权限。

### public SECURITY DEFINER 触发器函数

本轮核对到的 public SECURITY DEFINER 触发器函数均设置空 search_path，且 EXECUTE ACL 仅保留 postgres（未向 anon/authenticated/service_role 授予直接执行权限）：

- bump_comment_count：comments 插入/删除后维护帖子评论计数。
- bump_post_like_count：post_likes 插入/删除后维护点赞计数。
- enqueue_content_report：content_reports 插入后写入 moderation_review_queue。
- handle_new_user：auth.users 新用户创建后初始化 profiles。
- notify_on_comment、notify_on_follow、notify_on_post_like：按互动创建通知。
- touch_conversation：新消息插入后更新会话更新时间。

这些函数通过数据库触发器运行；直接 EXECUTE 被限制是正确方向。仍需在集成测试中验证触发器不会因权限或异常导致主业务写入意外失败，并验证通知/计数不会重复或错配。

### 本轮结论与待验证项

- 未发现四个交易 SECURITY DEFINER 函数向 anon/authenticated 开放直接 EXECUTE。
- private 会话函数有 auth.uid() 身份/成员校验；其余函数需结合具体 Storage/Data API 调用路径验证。
- private schema 当前对 anon/authenticated 有 USAGE，且部分函数有 EXECUTE；必须确认 private 不在 PostgREST exposed schemas 中，或对可被 RPC 调用的函数实施最小权限限制。
- public 触发器函数未授予普通角色直接 EXECUTE，且均设置空 search_path。
- 本轮没有发现可据此直接认定的已利用漏洞；也没有完成真实 REST RPC、Storage API、双用户越权或交易端到端测试。

本轮仅执行函数定义、ACL、schema 权限和触发器目录 SELECT 查询；未执行 DDL、REVOKE/GRANT、数据写入、Auth 配置更改、生产迁移或 Edge Function 部署。


## 25. Storage 桶访问模型与对象策略复核（2026-12-14，只读）

本轮读取 Storage buckets 配置、storage.objects RLS 状态、表权限和全部 storage.objects policies，并查阅 Supabase Storage 官方 Buckets 文档。没有上传、下载、覆盖或删除对象，也没有修改 Storage 配置。

### Bucket 实际配置

| Bucket | Public | 单文件大小限制 | MIME 限制 |
|---|---:|---:|---|
| avatars | 是 | 未设置 | 未设置 |
| post-media | 否 | 未设置 | 未设置 |
| product-media | 是 | 10 MiB | image/jpeg、image/png、image/webp |

### 访问模型解释

- avatars 与 product-media 是 public bucket。根据 Supabase 官方 Storage 说明，public bucket 的文件读取/服务会绕过对象读取访问控制；任何持有对象 URL 的人都可读取文件。对象上传、删除、移动、复制等管理操作仍受 Storage RLS 控制。
- post-media 是 private bucket。下载必须通过带用户 JWT 的 download 请求，或使用有时效的 signed URL；访问时会依据 storage.objects RLS policy 判断。
- 因此 avatars/product-media 的目录所有权策略保护的是写入、替换和删除边界，不代表文件内容本身是私密的。不得将证件、私人附件、未公开商品资料等放入这两个 public bucket。

### storage.objects 权限与 RLS

- storage.objects 当前启用 RLS。
- 目录权限显示 anon 与 authenticated 均有 storage.objects 的 SELECT、INSERT、UPDATE、DELETE 表级权限；实际能否操作仍由 storage.objects RLS policies 决定。
- anon 的读取策略仅涉及 avatars 与 post-media；未发现 anon 的 INSERT、UPDATE、DELETE policy。
- authenticated 的上传、更新、删除策略均限定 bucket_id，并将对象路径第一段与 auth.uid() 匹配。
- post-media 的读取策略调用 private.can_read_post_media(name)，另允许 authenticated 按自身用户目录读取。
- product-media 上传、更新、删除限定在 seller 自己的用户目录；bucket 本身为 public，因此读取是公开的。
- avatars 读取策略限定 bucket_id=avatars；该 bucket 本身也是 public。

### 当前对象数量观察

只读统计当前 storage.objects 在 post-media 中有 2 个对象记录；本次分组查询没有返回 avatars 或 product-media 的对象记录。该数量只是当前快照，不代表生产环境未来不会出现其他对象。

### 风险与待验证项

1. avatars 与 post-media 均未设置文件大小上限或 MIME 类型限制。应根据客户端上传能力和产品支持的图片/视频类型定义上限与白名单；特别是 post-media，需要覆盖图片、视频和实际转码流程，不能只凭扩展名判断文件类型。
2. public bucket 中对象 URL 一旦被分享，无法依靠对象路径 RLS 将其重新变为私密；头像和商品媒体必须按公开内容管理。
3. 对 post-media 需要使用真实匿名用户、作者本人、关注者、非关注者四种身份测试公开/关注者/私密帖子下载，并验证 signed URL 到期后的拒绝行为。
4. 需要验证同一用户目录内的文件覆盖、不同用户目录写入、路径穿越/异常文件名、删除和 CDN 缓存行为；本轮没有进行这些请求。
5. 当前对象目录只显示 2 个 post-media 对象，尚不足以证明大文件、视频、异常 MIME、批量上传和真实生产流量下的行为。
6. storage.objects 表级 CRUD 授权本身不等于匿名用户拥有写入能力；本轮没有发现 anon 写入/更新/删除策略。不能仅凭 has_table_privilege=true 将其定性为匿名可写漏洞。

### 官方依据

Supabase Storage Buckets 文档说明：private bucket 的下载受 RLS 控制，可通过带 JWT 的下载或限时 signed URL 访问；public bucket 的文件读取绕过访问控制，但对象管理操作仍受 RLS 控制：
https://supabase.com/docs/guides/storage/buckets/fundamentals

### 审计边界

本轮只读取 bucket 配置、storage.objects 权限、RLS policy 和对象数量；未执行 Storage API 上传/下载/覆盖/删除测试，未修改 bucket、RLS、ACL、Auth、数据库或 Edge Function。

## 26. 已部署 Edge Function 与仓库修复版本差异（2026-12-14，只读）

本轮通过 Supabase Edge Function 管理接口读取当前生产部署源代码，并与 GitHub 对应功能 PR 分支的源码逐行比较。未部署、覆盖或调用任何线上函数。

### 已确认的 Bearer 解析差异

当前生产部署：

| Function | 状态/版本 | JWT gateway verification | 部署源码中的 Bearer 正则 |
|---|---:|---:|---|
| customer-request-refund | ACTIVE / v1 | true | `^Bearer\\s+`（双反斜杠） |
| order-after-sales | ACTIVE / v2 | true | `^Bearer\\s+`（双反斜杠） |
| checkout-create-order | ACTIVE / v1 | true | `^Bearer\s+`（单反斜杠） |
| checkout-cancel-order | ACTIVE / v1 | true | `^Bearer\s+`（单反斜杠） |
| seller-orders | ACTIVE / v2 | true | `^Bearer\s+`（单反斜杠） |

在 JavaScript 正则表达式中，`\\s` 对应匹配字面反斜杠加 s，而不是空白字符类 `\s`。因此当前生产部署的 customer-request-refund 与 order-after-sales 在函数内部无法按标准 `Authorization: Bearer <JWT>` 格式剥离前缀；后续 `token === authorization` 检查会返回 `AUTH_REQUIRED`。这是代码逻辑可直接推导出的请求拒绝问题，尚未通过真实 HTTP 请求/日志统计确认线上请求量或实际影响范围。

### 仓库中已有的修正源码

- PR #10 分支 `work/payment-refund-foundation` 的 `supabase/functions/customer-request-refund/index.ts` 使用正确的单反斜杠 `\s+`。文件 blob：`fd9803eb18e7ef8de83e16a5405e600520bee7dd`。
- PR #12 分支 `work/commerce-after-sales-stacked` 的 `supabase/functions/order-after-sales/index.ts` 使用正确的单反斜杠 `\s+`。文件 blob：`e5d9d9a333fdbcc679720a09590f85a2c00e5782`。
- PR #12 文档记录 Bearer 解析修正提交：`fc4ffdf079d066f0227ea83cfe2c391f9d24830b`。
- PR #13 进一步增加售后累计数量保护，但该 PR 仍为 Draft/Open；其迁移未应用于生产。当前生产 order-after-sales v2 的错误码列表尚未包含 `RETURN_QUANTITY_EXCEEDS_REMAINING_PURCHASE`，与 PR #13 候选实现存在版本差异。

### 影响与处置

1. customer-request-refund 当前部署可能导致标准登录用户无法提交退款申请；这不代表已经发生真实退款，函数返回 `provider_refund_started: false` 的仓库逻辑仍明确不调用支付渠道。
2. order-after-sales 当前部署可能导致买家/卖家售后列表、申请创建和卖家审核请求均被函数内部提前拒绝。
3. checkout-create-order、checkout-cancel-order、seller-orders 的部署源码在该正则位置与仓库对应版本一致，未发现同一双反斜杠问题。
4. 修复源码已存在于 GitHub PR 分支，但不能据此认为生产函数已修复。需要按部署顺序审查 PR、Deno 类型检查与测试，再部署正确版本并以标准 JWT 做正反向 HTTP 验证。
5. 本轮没有部署 Edge Function、修改生产配置、读取或输出任何 secret 值，也没有创建退款/售后记录或真实资金操作。

### 验收要求

- 未登录请求应被 JWT gateway 拒绝。
- 有效用户 JWT 应能通过函数内部 auth.getUser(token) 验证。
- 无效/过期 JWT 应返回 401。
- 用户 A 不能读取或处理用户 B 的售后记录。
- 退款申请必须继续使用服务端验证的 user.id，不信任 body 中的 customer_id。
- 修复部署后核对 ACTIVE 版本、源码 hash，并通过真实 HTTP 请求验证。


## 27. 退款与售后 Edge Function 生产修复部署（2026-12-14）

本节更新第 26 节的部署状态。第 26 节记录的是部署前只读快照；以下为之后执行的生产部署与部署后源码核验结果。

### 生产部署结果

| Function | 部署前 | 当前生产版本 | 状态 | JWT gateway verification |
|---|---:|---:|---|---:|
| customer-request-refund | v1 | v2 | ACTIVE | true |
| order-after-sales | v2 | v4 | ACTIVE | true |

### 修复与版本同步

- 两个函数的 Bearer Token 解析均修复为标准 `/^Bearer\\s+/i`，避免把空白字符类误写为字面反斜杠加 s。
- customer-request-refund v2 的完整生产源码与 GitHub PR #10 分支 `work/payment-refund-foundation` 对应文件逐字一致。
- order-after-sales v4 部署为 GitHub PR #13 分支 `work/after-sales-quantity-guard` 的完整函数源码；与该分支文件逐字一致。
- 售后 v4 包含 `RETURN_QUANTITY_EXCEEDS_REMAINING_PURCHASE` 错误码映射，与累计售后数量保护 RPC 的候选实现配套。
- 两个函数均保持 `verify_jwt=true`；未关闭 JWT gateway 验证，未改变客户端身份来源，函数仍通过 `auth.getUser(token)` 验证令牌，并从已验证用户对象取得 user ID。
- 本次仅部署 Edge Functions；未执行 SQL migration、DDL、GRANT/REVOKE、Auth 配置修改、退款记录写入或真实资金退款。

### 尚未完成的验收

- 未使用专用测试账户完成有效 JWT、无效/过期 JWT 的真实 HTTP 正反向请求。
- 未完成买家 A/B 跨账户售后记录隔离测试。
- 未完成买家申请、卖家审核、数量累计上限的端到端生产沙盒验证。
- 退款函数只创建退款申请记录，响应仍为 `provider_refund_started: false`；没有支付渠道退款调用，也没有资金退回。
- 售后卖家接受申请不等于退款完成；退货物流、平台仲裁、渠道退款执行和渠道回调确认仍未完成。
- 本次日志查询未发现部署后这两个函数的新调用记录，因此不能声称真实业务请求已通过。

### 结论

生产函数已修复 Bearer Token 解析并同步到对应 GitHub 功能分支版本。退款当前为 v2 ACTIVE，售后为 v4 ACTIVE，JWT 验证均开启。**部署成功不等于端到端验收通过，也不代表真实退款已启用。**


## 28. 核心页面 PR 的 CI 验证快照（2026-12-14）

本轮只读取 GitHub Actions 状态与 job steps，没有修改代码、触发新的构建或合并 PR。以下结果对应当时读取到的各 PR 当前 head SHA。

| PR | 范围 | Head SHA（缩写） | Flutter CI | Run ID |
|---:|---|---|---|---:|
| #1 | Auth and safety | `e531e8f` | success（pull_request） | 49104388183 |
| #2 | Home feed | `c16d9ad` | success（push） | 49109887650 |
| #3 | Shorts | `a00a7af` | success（push） | 49122694164 |
| #4 | Create/publish | `ce723ce` | success（push） | 49123023529 |
| #5 | Notifications | `0c4f28e` | success（push） | 49123298887 |
| #6 | DMs/groups | `ffecfee` | success（push） | 49128924676 |
| #7 | Profile | `bc60076` | success（push） | 49128929392 |
| #8 | Commerce catalog/cart | `8efdaab` | success（push） | 49135118851 |

上述 8 个成功 job 均完成以下步骤：Flutter Analyze、Run tests、Build Android debug APK。部分分支还存在较晚的自动取消 run；表中列出的是对应 head SHA 可查到的成功 run，不把 cancelled run 当作失败，也不把它当作成功验收。

### 解释与限制

- PR #1–#8 当前仍为 Draft/Open、未合并；CI 通过不等于代码已进入 main。
- #2–#8 的成功记录由 push 事件触发；不能误称为 pull_request 事件检查。
- CI 证明云端静态分析、仓库测试和 Android debug APK 构建通过；不证明 iOS 构建、真机交互、Supabase 真实账户权限、媒体上传/播放、消息双账号流程或商城真实交易已通过。
- 仍需在真实设备上按游客、账户 A、账户 B 分别执行验收，并验证登录弹窗可关闭、游客可浏览五页、受保护动作才触发登录、邮箱回跳和退出登录。
- 商城支付仍保持不扣款；本节没有触发任何真实支付或退款。

### 当前整合建议

按依赖顺序先审查并整合 #1，再依次处理 #2、#3、#4、#5、#6、#7、#8。每次只推进一个依赖层，合并后更新下游 PR 的 base 并重新核对最新 head SHA 与 CI；不得仅凭旧 run 或旧 SHA 放行。


## 29. 登录验证回跳检查与修复（2026-12-14）

### 已核对的代码事实

- `lib/main.dart` 在 Supabase 初始化时启用 `AuthFlowType.pkce`。
- `lib/core/config/app_config.dart` 的回调地址为 `com.example.likedo://login-callback`。
- Android Manifest 注册了 scheme `com.example.likedo` 与 host `login-callback`。
- iOS `Info.plist` 注册了 `com.example.likedo` URL scheme。
- 注册请求通过 `emailRedirectTo: AppConfig.authCallback` 指定移动端回调。
- `AuthService` 监听 `onAuthStateChange` 并通知 UI；Profile 使用 `AnimatedBuilder` 更新登录状态。
- `requireSignIn` 只在受保护操作需要时显示可关闭的登录弹窗，路由没有全局 AuthGate，游客可继续进入五个主页面。

### 本轮代码修复

发现注册用户从邮箱完成确认并返回应用后，认证会话即使建立，注册弹窗也可能仍显示“请检查邮箱”提示。本轮在 `AuthDialog` 增加 `AuthService` 状态监听：检测到有效登录会话后关闭当前登录弹窗，并在 dispose 时移除监听；使用完成标记避免重复 pop。

代码分支：`work/auth-and-safety-foundation`
提交：`f0182371b89be26b6a0d182b63b591f8025a6d7a`（功能修复）；随后提交 `557015a8e076f3caaa8efc706d09c659a5673657`（格式整理）。

### CI 验证结果

针对最新提交 `557015a8e076f3caaa8efc706d09c659a5673657` 的 GitHub Actions pull_request run `49254944931` 已完成，结论为 `success`。Flutter Analyze、Flutter Test、Android Debug APK 构建均成功。

该分支现有测试文件 `test/widget_test.dart` 目前只有 LikeDo 应用启动测试，没有专门覆盖邮箱回跳、AuthDialog 自动关闭、双账户隔离或真实 Supabase 会话交换的测试。因此 CI 通过只证明当前静态分析、现有测试和 Android Debug APK 构建通过，不等于真实登录闭环验收通过。

### 尚未核实的生产配置与验收

- 当前可用的 Supabase 连接器没有提供读取 Auth URL Configuration / Additional Redirect URLs 的接口，因此无法独立确认生产项目是否已将精确回调 `com.example.likedo://login-callback` 加入允许列表。
- 未读取或修改 Auth 邮件模板，无法确认当前确认邮件模板是否按项目实际回调配置生成链接。
- 没有可用测试账号，也没有执行真实注册邮件点击、Android/iOS 系统唤起、PKCE code exchange 的端到端验证。
- Supabase 官方 Flutter 指南要求将自定义 scheme 注册为 Additional Redirect URL，并在平台注册 deep link；`redirectTo` 必须与允许列表匹配。参考：[Flutter 指南](https://supabase.com/docs/guides/getting-started/tutorials/with-flutter)、[Redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls)、[Native Mobile Deep Linking](https://supabase.com/docs/guides/auth/native-mobile-deep-linking)。

### 结论与下一步

代码层的登录回跳自动收起弹窗修复已通过当前 GitHub CI。生产 Auth redirect allowlist、邮件模板和真实设备邮箱确认流程仍未核实；登录注册不得标记为完整生产验收通过。下一步应先补充可隔离的 AuthDialog/认证状态测试，再使用专用测试账户完成 Android 与 iOS 邮箱回跳验收。


## 30. 2026-12-15 开发状态续核（GitHub / Supabase 实际读取）

本节为 2026-12-15 继续核查结果。仅记录可从当前 GitHub 与 Supabase 读取到的证据；没有合并 PR、修改数据库、部署函数或执行真实支付。

### 30.1 核心客户端 PR 最新 head 与 CI

| PR | 模块 | 当前 head SHA | 最新可查 Actions 结果 | 触发事件 | 状态 |
|---:|---|---|---|---|---|
| #1 | Auth / Safety | `d1ff266f41c63104ce5a533cf091cc11e429a3bc` | run 49349515573 success | pull_request | Analyze、Test、Android Debug APK、artifact upload 均成功 |
| #2 | Home Feed | `5758da38fb1c142a685121a3c04e3e11b962cfcf` | run 49310149052 success | push | Analyze、Test、Android Debug APK 均成功 |
| #3 | Shorts | `cfbce8f7d16b7a9c3251ea013cc77b638823e96a` | run 49314139224 success | push | CI 成功 |
| #4 | Create / Publish | `ce723ceb55a9d4342a2253424a10904f40ed5dc2` | run 49123023529 success；后续 run 49123163463 cancelled | push | 有成功构建；取消 run 不作为失败或成功验收 |
| #5 | Messages / Notifications | `1a03c9d6209be1b5fc53579d181cc111baa835aa` | run 49315060756 success | push | CI 成功 |
| #6 | Direct / Group Messaging | `6ce8256bac70c58a985032f917cb4cdee0c3989d` | run 49337517395 success | push | CI 成功 |
| #7 | Profile | `0f42e6ec19efdf4c6204a03fc14674baf02e228a` | run 49343321836 success | push | CI 成功 |
| #8 | Commerce Catalog / Cart | `c3db3fc682743ff03fd16bc37c36d0c43bf09334` | run 49348270981 success | push | CI 成功 |

以上 PR #1–#8 仍为 Draft/Open，且采用堆叠分支：#1 → #2 → #3 → #4 → #5 → #6 → #7 → #8。CI 成功不代表已合并；push 事件成功不应误写成 pull_request 检查。Android Debug APK 构建不代表 iOS 构建或真机验收。

### 30.2 登录基础最新检查

PR #1 的最新 head 已包含独立 AuthDialog widget tests 与 Settings guest test。Actions run 49349515573 的 Analyze、Run tests、Build Android debug APK、Upload Android debug APK 全部成功。测试覆盖关闭登录弹窗、无效邮箱校验、中文登录原因提示，以及游客设置页不显示退出登录入口。

尚未完成专用账户的真实邮箱确认、Android/iOS Deep Link / PKCE 回跳、会话恢复与退出登录真机验收；生产 Auth Redirect URL allowlist 和邮件模板仍未通过当前连接器核实。

### 30.3 首页 Feed 代码与数据库策略交叉核验

PR #2 已新增 FeedPost、FeedRepository 和首页分页 UI。代码实现包括公开 posts/profile 联查、下拉刷新、分页、加载/错误/空状态、关注频道登录提示、直播频道筛选，以及对 private `post-media` bucket 创建短时 signed URL。推荐、附近和商城频道显示未接入提示，不伪装成已上线功能。

本轮重新读取生产 `pg_policies`，确认：
- anon 对 posts 的 SELECT 策略仅允许 `visibility='public'`。
- authenticated 对 posts 的 SELECT 策略允许公开内容、本人内容，以及当前用户关注作者发布的 followers 内容。
- anon 对 profiles 有读取策略；authenticated 可读取 profile。
- follows 的 SELECT 策略仅授予 authenticated；用户只能以自己的 follower_id 创建/删除关注关系。
- anon 与 authenticated 对 post-media 的 SELECT 策略均调用 `private.can_read_post_media(name)`；private bucket 仍保持 private。
- post-media 的上传、更新、删除策略按对象路径第一段与 auth.uid() 匹配。

因此 PR #2 的核心查询方向与当前 RLS / Storage 策略相符；这属于策略定义交叉核验，不等于已完成真实 anon、用户 A、用户 B 的 API 越权测试或 signed URL 端到端验收。

### 30.4 Supabase 当前生产快照

- 项目 `fjrqkucfylfxmsyvvfvq`（Likedo），区域 `ap-northeast-2`，状态 `ACTIVE_HEALTHY`，PostgreSQL 17.12。
- migration history 当前返回 34 条已登记迁移。
- public schema 当前返回 26 张表，全部显示 RLS enabled。
- 当前只读行数快照：profiles 1 行、posts 4 行；不代表业务数据完整或内容质量验收。
- 当前 Edge Functions：checkout-create-order v1 ACTIVE、checkout-cancel-order v1 ACTIVE、order-after-sales v4 ACTIVE、customer-request-refund v2 ACTIVE、seller-orders v2 ACTIVE；以上均 verify_jwt=true。
- 退款与售后函数部署状态已核实，但未因此证明有效 JWT、跨账户隔离、真实售后流程或真实退款端到端测试通过。
- Airwallex webhook adapter 仍仅在 PR #20 候选代码中，未部署；支付渠道资格、Sandbox 与真实扣款均未通过验收。

### 30.5 当前执行门槛与下一步

1. 不合并 PR #1–#8，直到对应代码审查、依赖链检查、最新 head CI 和 Android/iOS 真机验收完成。
2. 继续审查 PR #2 首页数据映射、媒体访问和分页边界；以 anon、用户 A、用户 B 验证公开/关注者/私密内容隔离。
3. 继续完成 Shorts、Create、Messages、Profile 的真实交互闭环，不以静态占位 UI 代替功能。
4. 对登录回跳使用专用测试账户完成 Android/iOS 邮箱确认和退出登录验证。
5. 商城支付继续保持不启用生产扣款；先完成渠道书面资格确认、Sandbox、金额币种/订单绑定和 Webhook 正反向测试。
6. 所有生产数据库变更仍采用经审查的增量迁移；本次续核没有修改任何数据库对象或数据。


## 31. 首页 PR #2 交互完整度复核（2026-12-15，只读代码审查）

本节对 PR #2 的首页代码进行第二轮静态审查。没有修改功能代码或生产数据。

### 已有结构

- 首页顶部频道包含：全部、推荐、关注、直播、附近、商城。
- 右侧已显示投屏、搜索、扫码三个入口。
- 全部频道连接 Supabase 公开帖子，支持分页、下拉刷新和加载/错误/空状态。
- 关注频道要求登录；直播频道按 `content_type='live'` 过滤。
- 推荐、附近、商城均明确显示建设中状态。
- 私有 post-media bucket 继续保持 private；客户端尝试通过 Storage signed URL 读取媒体。

### 尚未形成真实交互的控件

静态代码检查确认以下项目仍是占位或展示层，不应标记为完成：
1. 投屏、搜索、扫码目前只显示“功能正在建设中”提示，没有打开真实页面或系统能力。
2. 顶部分类标签目前只是文本展示，没有筛选帖子或切换分类的行为。
3. Feed 卡片中的点赞、评论目前只显示图标和计数，没有点击事件或 repository 写入。
4. 作者区域目前展示头像、昵称和用户名，没有打开个人主页或关注按钮。
5. 视频内容目前显示缩略图与播放图标，没有真正的视频播放/全屏播放控制。
6. 图文合集、视频合集、商品内容目前尚无各自专用卡片和跳转行为。

### 下一轮首页实现顺序

1. 先为 FeedPost 补齐稳定的媒体类型/资源路径解析与 UI 测试；为 signed URL 失败、对象不存在和分页重复建立可验证处理。
2. 接入点赞/取消点赞、评论列表/提交、关注/取消关注和作者主页导航；写入必须由当前 Auth 身份驱动，并以 RLS 为最终权限边界。
3. 接入真正的视频播放组件与生命周期控制，避免滚动列表同时播放多个视频。
4. 将分类标签接入服务端过滤或明确标为未启用；搜索、投屏、扫码应在页面未实现前保持明确的禁用/建设中提示。
5. 对 anon、账户 A、账户 B 分别验证 public、followers、private 三类帖子及其媒体访问；完成 Android/iOS 真机验收后再考虑推进 PR #2。

### 代码审查结论

PR #2 当前是“可读取公开内容的首页 Feed 基础”，不是完整的社交首页闭环。其 CI 成功且主要 RLS 查询方向与当前策略相符；点赞、评论、关注、作者导航、实际视频播放、分类筛选与系统工具入口仍待实现和验收。


## 32. 2026-12-15 第二轮续核：CI、分支与迁移源文件（只读核验）

本节记录本轮重新读取到的 GitHub Actions、PR 元数据、Supabase migration history 与仓库目录结果。没有合并 PR，没有修改生产数据库、Auth 设置、Storage、Edge Functions 或支付状态。

### 32.1 最新 CI 与制品

| PR | head SHA | Actions run | 触发事件 | 结果 |
|---:|---|---:|---|---|
| #1 Auth / Safety | `d1ff266f41c63104ce5a533cf091cc11e429a3bc` | `49349515573` | pull_request | Analyze、Tests、Android Debug APK、artifact upload 全部 success |
| #8 Commerce Catalog / Cart | `0381fa87c9df727dacb40171b1fa6d48fdea8103` | `49471876696` | push | Analyze、Tests、Android Debug APK、artifact upload 全部 success |

- PR #1 制品：`likedo-android-debug-apk`，artifact ID `16790812113`，大小 87,361,136 bytes，GitHub 显示有效期至 2026-12-28。
- PR #8 制品：`likedo-android-debug-apk`，artifact ID `16847982282`，大小 88,433,529 bytes，GitHub 显示有效期至 2026-12-22。
- 两者均为 CI 生成的 Android Debug APK，不是签名 Release APK，也没有进行设备安装或真实设备验收。
- PR #1、#8 仍为 Draft/Open/未合并；CI success 不代表进入 main。

### 32.2 分支冲突与整合状态

- PR #3 Shorts：base `work/home-feed-foundation`，head `work/shorts-player-foundation`；比较结果 `diverged`，head 相对 merge base 有 16 个提交，base 有 3 个提交未包含在 head；GitHub PR 元数据当前 `mergeable=false`。
- PR #6 Direct / Group Messaging：base `work/messages-notifications-foundation`，head `work/direct-and-group-messaging`；比较结果 `diverged`，head 相对 merge base 有 12 个提交，base 有 2 个提交未包含在 head；GitHub PR 元数据当前 `mergeable=false`。
- PR #21 主规划文档：与 main 的比较结果为 `ahead`、`behind_by=0`，刷新 PR 元数据后 `mergeable=true`；仍为 Draft/Open/未合并。
- 本轮未强行合并或重写 #3、#6 的历史，避免覆盖共享数据层和消息逻辑。

### 32.3 Supabase migration source-of-truth 缺口

- 当前生产项目 migration history 返回 34 条已登记迁移，最后一条为 `20261214002707 commerce_after_sales_exact_amount_rpc`。
- 仓库 main 分支没有 `supabase/` 目录。
- `work/airwallex-webhook-verification` 分支的 `supabase/migrations/` 目录只有 10 个 SQL 文件，时间范围从 `20261214010100` 到 `20261214020400`；这 10 个文件属于后续 checkout / after-sales / payment 阶段。
- 因此，生产 34 条 migration history 与仓库现有 10 个 SQL migration 文件不能一一对应；此前已经部署的基础 Auth、Feed、Messaging、Commerce catalog/cart 等迁移源文件没有在当前检查的主分支或该支付分支目录中找到。
- 当前检查的 main 与 `work/airwallex-webhook-verification` 分支均未找到 `supabase/config.toml`。
- Supabase migration list 只返回版本号和名称，不包含原始 SQL 正文。不能仅凭迁移名称重建历史 SQL，也不能把一份新建的空白 baseline 冒充原始迁移。

**处理门槛：** 在任何新增生产 DDL、GRANT/REVOKE 或迁移部署之前，先从可信备份、原始开发环境、历史提交/分支或部署归档恢复并核对全部 34 条迁移的真实 SQL；逐项与生产 schema 对照后，再建立可重复的迁移基线。不得重新执行已经在生产运行过的迁移，也不得用猜测 SQL 填补缺失历史。

### 32.4 本轮 Supabase Advisor

- 当前项目状态：`ACTIVE_HEALTHY`，PostgreSQL 17.12。
- Security Advisor 当前返回 1 条 warning：Leaked Password Protection Disabled。文档建议启用泄露密码检测；本轮没有更改 Auth 配置。
- Performance Advisor 当前返回 0 条 warning 及以上级别 issue。
- Advisor 当前无性能告警，不代表之前记录的表权限过宽、Storage 限制不足等人工审查项已自动修复；这些仍需独立核对，不能仅凭 Advisor 无告警结案。

### 32.5 下一步执行顺序

1. 先恢复 34 条生产迁移的真实 SQL 与配置来源，建立可复现的数据库迁移历史。
2. 对 PR #3、#6 建立临时整合分支，按文件逐项解决冲突并重新跑最新 CI；不直接覆盖原功能分支。
3. 复核 anon/authenticated 表级 ACL、默认权限、Storage 文件大小与 MIME 限制，再准备独立、可回滚的安全修复迁移；生产执行前仍需单独审批。
4. 完成 Auth 邮箱回跳、Shorts 播放、双账户消息和商城下单的真实设备 / API 验收。
5. 支付保持不扣款，直到支付机构资格、Sandbox 交易、Webhook、对账和退款闭环均通过验证。


## 33. 2026-12-15 模块整合推进记录

本轮在不修改 main、不合并现有 PR、不触碰 Supabase 生产数据库的前提下，完成两条独立整合线：

- Shorts + Home：建立整合 PR #22（`integration/shorts-home-feed-20261215`），以 Shorts 播放器为主体，带入最新 Home 页面实现，并保留 Following 频道允许 RLS 控制 followers-only 内容的查询行为。当前 PR mergeable=true。验证提交：`266b4b4a954f04fb98e053ecd453b08d2597381b`；Flutter CI run `49482634293` 已启动。
- Messages + Notifications：建立整合 PR #23（`integration/messages-notifications-20261215`），以最新消息/通知基础分支为基线，整合私聊、群聊模型、会话仓库、会话页面和测试；保留互动通知 Tab。当前 PR mergeable=true。验证提交：`77ad5be57a69c2f7028ae5a20f522f5ab077958f`；Flutter CI run `49482655656` 已排队。

注意：PR #22/#23 均为 Draft、未合并。GitHub 当前报告无合并冲突，但仍须等待 Analyze、Tests、Android Debug APK CI 结果；CI 通过也不等于真机验收。原 PR #3/#6 保留，不做强推或覆盖。下一步根据 CI 结果修复实际失败，再审查迁移历史缺口。


### 33.1 Supabase 生产环境只读核验（消息与 Shorts 依赖）

本轮只执行只读 catalog 查询，未执行任何 DDL、DML、GRANT、REVOKE 或函数部署：

- 消息 RPC 已存在：`public.find_or_create_direct_conversation(uuid)`、`public.create_group_conversation(uuid[], text)`、`public.mark_conversation_read(uuid)`；对应内部实现位于 `private` schema。
- 三个内部函数均为 SECURITY DEFINER、空 search_path，并在函数体中验证 `auth.uid()`；群聊限制 2–50 人，私聊禁止给自己发消息，已读操作验证会话成员身份。
- 上述 public RPC 对 authenticated 可执行；客户端消息仓库使用的 RPC 名称与参数键和数据库签名匹配。
- `conversations`、`conversation_members`、`messages`、`notifications` 均启用 RLS；当前策略包括会话成员读取、成员发送本人消息、通知接收者读取及更新。
- Shorts 依赖表 `posts`、`post_likes`、`bookmarks`、`comments`、`follows` 均启用 RLS；匿名用户可读取公开帖子与公开帖子评论，互动写入策略限定 authenticated 用户。
- 以上只证明数据库对象、策略和代码调用契约存在，不代表实时双账号、推送、播放性能或端到端设备验收已完成。


### 33.2 数据库迁移历史缺口复核

再次读取 Supabase 生产迁移清单：当前共 34 条，最新为 `20261214002707 commerce_after_sales_exact_amount_rpc`。仓库各业务分支中能找到的 SQL 迁移仍只有 10 条，时间范围从 `20261214010100` 到 `20261214020400`；这些是生产当前迁移记录之后的支付/订单增量，并不包含生产已有的 34 条基础迁移源文件。main 及社交/消息基础分支没有 `supabase/migrations` 目录。不得将这 10 条增量误当成完整数据库基线，也不得仅凭迁移名称重建后直接部署。


## 34. 2026-12-15 生产迁移清单与统一集成推进基线

### 34.1 生产迁移清单（Supabase 实时只读读取）

本轮再次从生产项目 `fjrqkucfylfxmsyvvfvq` 读取 migration history，确认共 **34 条**。以下为数据库返回的实际版本号和名称，属于当前生产已登记记录，不代表已恢复原始 SQL 文件：

| Version | Migration |
|---|---|
| 20261212094144 | harden_post_visibility_policies |
| 20261212094204 | optimize_rls_auth_uid_calls_part1 |
| 20261212094210 | optimize_profile_rls_auth_uid_calls |
| 20261212094245 | remove_unneeded_public_table_privileges |
| 20261212095947 | harden_direct_conversation_functions |
| 20261212100045 | isolate_security_definer_helpers |
| 20261212101942 | add_missing_foreign_key_indexes |
| 20261212101958 | harden_auth_profile_trigger_search_path |
| 20261213061037 | allow_guest_read_public_post_comments |
| 20261213061143 | enable_realtime_notifications |
| 20261213062428 | restrict_avatar_bucket_object_listing |
| 20261213062448 | allow_text_posts |
| 20261213063126 | tighten_notification_follow_and_storage_permissions |
| 20261213063216 | add_post_media_library |
| 20261213063315 | generate_social_activity_notifications |
| 20261213063342 | protect_post_counters_and_comment_thread_integrity |
| 20261213063459 | add_public_profile_social_stats_rpc |
| 20261213063543 | isolate_profile_stats_privileged_function |
| 20261213065104 | add_content_reporting_and_moderation_foundation |
| 20261213065334 | allow_users_to_read_own_moderation_actions |
| 20261213105543 | harden_trigger_search_paths_and_moderation_fk_indexes |
| 20261213153436 | add_secure_group_messaging_and_read_receipts |
| 20261213155932 | commerce_catalog_cart_foundation |
| 20261213160121 | commerce_cart_guest_privilege_hardening |
| 20261213160159 | commerce_cart_stock_guard |
| 20261213160302 | commerce_orders_payment_ledger_foundation |
| 20261213160309 | commerce_order_rls_recursion_fix |
| 20261213160411 | commerce_catalog_rls_policy_consolidation |
| 20261213161513 | commerce_customer_addresses |
| 20261213161547 | commerce_default_address_rpc |
| 20261214002347 | commerce_after_sales_foundation |
| 20261214002414 | commerce_after_sales_open_request_guard |
| 20261214002425 | customer_refund_requests |
| 20261214002707 | commerce_after_sales_exact_amount_rpc |

### 34.2 本轮生产状态核对

- public schema 当前可见业务表共 26 张，全部启用 RLS。
- Security issues 当前有 1 项 warning：Supabase Auth 的 Leaked Password Protection 未启用。
- Health issues 当前无 warning 及以上问题。
- 本轮没有执行生产 DDL、DML、GRANT/REVOKE、Edge Function 部署或支付操作。
- 生产 migration history 只提供版本号和名称；仍需从实际数据库 catalog 导出表结构、约束、索引、RLS policies、函数、触发器、类型和 Storage bucket 配置，形成可审计的 schema snapshot。该 snapshot 不能冒充原始 34 条迁移 SQL，也不能未经比对直接当作可重放 migration。

### 34.3 集成策略调整

- 不再新增平行功能 PR，优先消化现有依赖链。
- #22 Shorts + Home、#23 Messages + Notifications 已有独立整合分支；此前 CI Analyze、Tests、Android Debug APK 均通过，但尚未完成双账户、真实设备和端到端验收。
- #3/#4/#6 等原始分支与整合分支之间存在分叉时，保留原分支作为来源，不强推覆盖；先以文件差异和测试结果决定整合内容。
- 不在没有显式审批的情况下合并 PR 到 main；统一集成候选分支可独立构建和验收。
- 支付模块继续保持不发起真实扣款。真实支付开放前必须完成支付机构资质确认、Sandbox 支付、Webhook 签名与幂等、支付账本对账、退款闭环和异常恢复。

### 34.4 当前阻塞项

1. 生产数据库 schema snapshot 尚未完整导出并提交到仓库。
2. 主仓库缺少生产早期 34 条迁移的原始 SQL，需继续从 Git 历史、其他分支或部署归档搜寻；找不到时，以经核验的当前 schema snapshot 建立新的迁移管理起点，并清楚标记其为 snapshot baseline。
3. 统一集成候选尚未形成，PR #22/#23 尚未合并，核心模块跨页面验收未完成。


### 34.5 生产 Schema Snapshot 已建立

- 已通过生产数据库只读 catalog 查询，导出并提交 `docs/supabase/production-schema-snapshot-2026-12-15.json`。
- 文件包含 26 张 public 业务表的列定义、155 项约束、97 项索引、63 条 RLS policy、24 个 public/private 函数定义、9 条触发器记录、3 个 Storage bucket 元数据项，以及 378 条 public 表权限记录。
- Snapshot commit：`adf5bfb385b30be968651fc685c01d5ffdec7460`。
- 该文件是当前生产结构的只读证据快照，不含业务行数据，不是可直接执行的 SQL migration；后续需在独立空白 Supabase 环境验证可重建性，并逐项对比函数依赖、Storage policy、Realtime publication、默认 ACL 和项目配置。


### 34.6 2026-12-17 主干审计与工程治理

#### 主干状态与旧 PR 收敛

- 当前 `main` HEAD：`5d23c59a25171bafbb46f87c7455b1676479d550`（docs: record merged logout confirmation）。
- 已逐项核对当前 `main` 的认证、首页、短视频、发布、通知、私信/群聊、个人主页和商城实现。
- 历史 PR #1–#8、#22、#23 已添加审计说明并关闭，全部为 closed / unmerged。关闭原因是这些分支已明显落后或与当前 `main` 分叉，而相关功能已有更完整的当前主干实现。关闭旧 PR 不代表删除功能，也不代表这些功能已经完成生产验收。
- 当前代码审查与后续开发必须以 `main` 最新代码为准，不再从上述历史分支继续叠加。
- PR #21（本主规划文档）仍为 Draft，尚未合并；在获得明确批准前不合并到 `main`。

#### 当前代码能力与验收状态区分

- 认证：当前主干已有 PKCE 初始化、邮箱回调、游客浏览入口、登录注册弹窗、会话状态监听、密码重置/恢复及退出确认。Supabase Auth stream listener 已提供 `onError` 处理。仍需真实邮箱、冷启动回调、过期会话和双账号设备验收。
- Home / Shorts / Create：当前主干已有 Supabase feed、短视频播放与翻页、互动入口、发布和媒体上传代码。仍需真实媒体、私有 Storage、异常重试、账号隔离和设备验收。
- Messages：当前主干已有通知分类、私信/群聊、Realtime 更新及按账号切换清理消息状态的保护。仍需双账号实时收发、成员权限、RLS 和未成年人保护验收。
- Profile：当前主干已有个人资料与社交数据读取/编辑实现。社交关系完整闭环和真实账号验收仍需继续。
- Shop：当前主干已有商品目录、商品详情/规格、购物车、地址、订单和卖家商品管理页面。不能据此宣称支付闭环完成；服务端定价、库存锁定、真实支付、Webhook、退款和对账仍未验收。

#### 新发现的 Android 发布风险

- 当前 `android/app/src/main/AndroidManifest.xml` 原先缺少 `android.permission.INTERNET`，而 debug/profile manifest 单独声明该权限，不能据此证明 release APK 含有网络权限。
- 已建立修复 PR #33：`fix(android-release-internet-permission-20261217`，在主 manifest 声明 INTERNET 权限。
- PR #33 同时扩展现有 GitHub Actions 校验：构建 Android release APK，并通过 Android build-tools 的 `aapt dump permissions` 验证最终 APK 含有 INTERNET 权限。该 PR 尚未合并，须以最终 CI 结果为准。

#### CI 与仓库治理

- 保留现有 GitHub-hosted CI，不更换 runner 架构。
- 当前 main commit 的重新验证运行：GitHub Actions run `50057770432`，记录时仍在运行；较早 run `50028301157` 的 validate 与 Android emulator smoke job 成功，但 iOS job 被取消，因此不能标记为完整通过。
- PR #33 当前验证运行：`50065803225`，记录时仍在运行，包含 Android release build 和权限检查。
- GitHub 当前返回 `main` 未启用 branch protection（`protected=false`）。这意味着 required reviews / required status checks 尚未由分支保护规则强制执行。需要仓库管理员权限配置；当前连接未执行该设置。
- 生产 Supabase 仍保持只读审计。本轮没有生产 DDL、DML、权限变更、Edge Function 部署或真实支付操作。
- PR #32 音频功能已合并到 `integration/likedo-system-test-20261217`，不是 `main`，也不是生产部署；其数据库迁移仍需独立环境验证与审批。

#### 下一步执行顺序

1. 完成 PR #33 Android release APK 权限验证，修复任何 CI 暴露的问题。
2. 完成当前 main 的完整 CI，保留 iOS 模拟器和 Android smoke 证据。
3. 在当前 main 基线上建立认证、游客浏览、发布、消息的端到端验收清单，重点覆盖游客、账号 A、账号 B。
4. 检查 Supabase RLS / Storage policy 与客户端调用的一致性；仅在独立测试环境执行写入测试。
5. 之后再推进商城支付沙盒闭环；生产支付和生产数据库变更必须单独审批。


### 34.7 当前测试证据与验收缺口

#### 已存在的自动化测试证据

- `test/app/guest_navigation_test.dart`：验证游客可以进入 Home、Shorts、Create、Messages、Profile 五个主 Tab，不会被全局登录门禁拦截。
- `test/features/create/create_screen_guest_test.dart`：验证游客可以浏览发布类型，并能关闭需要登录的发布提示。
- `test/shared/widgets/auth_dialog_test.dart`：验证登录弹窗说明触发原因、忘记密码入口和关闭行为。
- `test/features/auth/reset_password_screen_test.dart`：验证新密码长度和确认密码一致性。
- `test/features/home/feed_post_test.dart`、`test/features/shorts/shorts_comment_test.dart`、`test/features/messages/chat_models_test.dart` 及商城模型/仓储测试覆盖了部分数据映射和业务规则。
- 当前主干 CI 包含 Flutter analyze、Flutter tests、Android debug APK、iOS simulator build/launch screenshot，以及非阻塞 Android emulator launch smoke test。

#### 尚未覆盖的关键验收

1. 真实邮箱注册、邮件送达、邮件链接冷启动和 App 已在后台时的回调恢复。
2. 登录、刷新 token、过期 token、断网恢复、退出登录和账号切换的设备级验证。
3. 账号 A 与账号 B 的消息、通知、关注动态、收藏、个人资料隔离。
4. 两个真实账号的 Realtime 私信/群聊收发、已读回执和成员退出/拉黑行为。
5. 私有媒体上传、签名 URL 读取、上传失败重试及非本人访问拒绝。
6. RLS / Storage policy 的 anon、authenticated A、authenticated B 三种身份矩阵。
7. Android release APK 的网络权限验证（由 PR #33 增加候选 CI 门禁，等待结果）。
8. iOS/Android 真机体验、弱网、应用后台/恢复、媒体播放资源释放和性能验收。

#### 验收结论

- 现有 widget/unit tests 证明部分页面和模型行为，不等于 Supabase 真实账号集成测试。
- GitHub Actions 模拟器启动成功不等于真实设备验收。
- 在上述关键项形成可复现证据前，认证、社交、消息和发布均只能标记为“代码基础已存在 / 部分自动化验证”，不得标记为“端到端完成”或“可正式发布”。


### 34.8 2026-12-17 商城结算安全复核

#### 历史 PR 与当前主干

- PR #9–#10、#12–#20 已添加审计说明并关闭，全部 closed / unmerged。PR #11 此前已关闭。
- PR #10、#12–#20 的 head commits 已包含在当前 main（对比 main 与对应 head，ahead_by=0）；PR #9 仅剩旧 UI 差异，当前 main 已有更新版本的购物车、结算、订单和卖家订单页面，并包含账号切换监听及异步请求用户绑定保护。
- 关闭旧 PR 不代表支付、退款、售后或 Airwallex 已在生产部署，也不代表这些业务已端到端验收。

#### 生产只读审计：checkout_create_orders

2026-12-17 通过只读 SQL 查询生产 Supabase 项目 `fjrqkucfylfxmsyvvfvq`：

- 生产函数 `public.checkout_create_orders(uuid, uuid, text)` 存在，owner 为 `postgres`，属性为 `SECURITY DEFINER`。
- 当前函数配置为 `search_path=public, pg_temp`，需要收紧。
- 当前 ACL 为 `postgres` 和 `service_role` 可执行，未授予 `anon` / `authenticated`；保留这一服务端权限边界。
- 当前生产函数缺少 `VARIANT_REQUIRED` 校验：若购物车对带规格商品未提供 `variant_id`，存在按商品基础价格/基础库存创建订单、绕过 SKU 价格和库存的风险。
- 生产迁移 ledger 中没有 `20261216070000` 版本记录，确认仓库候选迁移尚未应用到生产。

#### PR #25 处置

- PR #25 `Harden checkout SKU guard search_path` 仅修改迁移中函数的 search_path 设置，并补上带规格商品必须选择有效 SKU 的守卫。
- 静态代码审查：函数中的业务表和 helper function 均使用 `public.*` 限定；PostgreSQL 内建函数由 `pg_catalog` 解析；保留 `service_role` 独占 EXECUTE 权限，修复方向正确。
- PR #25 继续保持 Draft。合并前必须在隔离数据库证明：无 variant_id 的规格商品会被拒绝；有效 SKU 使用 SKU 价格和库存；库存不足时不会留下部分订单/购物车变更；幂等键不会重复预留；函数 search_path 为空且 anon/authenticated 无执行权限。
- 不得在生产环境直接运行此迁移。必须先建立隔离环境并完成上述测试，再经过独立审查和生产变更审批。

#### 当前商城状态

- 当前客户端与仓库中已存在购物车、订单创建、库存预留、售后、退款、支付意图、定价引擎和 Airwallex webhook 的代码/迁移候选。
- 这些代码存在不等于生产数据库已迁移、Edge Function 已部署、Airwallex 商户已获准、真实扣款/退款/对账已成功。
- PR #25 是当前明确的结算安全阻塞项；支付沙盒与真实支付资格审批仍是后续独立门禁。
