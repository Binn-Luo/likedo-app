# LikeDo 端到端交付基线（2026-12-19）

**审计日期：** 2026-12-19（UTC+8）  
**仓库基线：** `main` / `81518b2ddea0f698381d041094e31a45fc80c677`（PR #69 尚未合并）  
**范围：** Flutter 路由与页面、主要 Repository、自动化测试清单、Supabase 生产迁移登记 / 表 / Storage / Edge Functions。  
**性质：** 源码与生产环境只读盘点，不是发布验收、渗透测试或真机验收。

> 本文将“代码存在”“自动化测试通过”“生产已部署”“真实业务闭环”分开记录。任何一项不能自动证明下一项。

## 1. 产品基准（不可擅自改变）

- 全球市场；首发中文、英文，预留更多语言；按各地区法律实施未成年人保护。
- 五个底部主页面：Home、Shorts、Create、Messages、Profile；底部标签隐藏。
- 首页频道：全部、推荐、关注、直播、附近、商城；商城不增加底部导航。
- 游客可以浏览五个主页面和允许公开展示的内容；需要账户的动作才弹出可关闭登录窗口。
- 第一阶段范围包含商城与支付。
- 首页是混合信息流，支持长视频、短视频、图文、直播、短剧、合集和文字内容。
- 个人页保留获赞、关注、粉丝、互关；作品、私密、喜欢、收藏合并在作品区；提供全部功能、开直播和退出登录入口。
- 广告适度，符合条件的创作者可参与收益分成；广告位、曝光 / 点击 / 观看事件、审核和权限需要预留。

## 2. 仓库结构与测试覆盖

本次读取 GitHub main 的完整文件树：

- Flutter 功能源码约 42 个文件，覆盖 auth、home、shorts、create、messages、nearby、profile、settings、shop。
- 18 个 Flutter 测试文件。
- 24 个 Supabase SQL / shell 测试文件。
- 61 个仓库迁移 SQL 文件。
- 没有 `lib/features/live/` 直播功能模块。
- 没有命名为 ads / advertising / creator revenue 的功能源码目录或测试文件。
- 没有独立 AuthScreen；当前登录入口是共享的 `AuthDialog`。

测试文件存在不等于所有业务流程都已被集成测试覆盖。当前测试分布集中于 guest navigation、create draft/media policy、feed model、message model、nearby location、shop address/product、currency formatting 和共享认证弹窗等；尚未看到覆盖全部关键流程的双账号端到端测试套件。

## 3. 五个主页面与路由

| 模块 | 当前源码事实 | 状态与主要缺口 |
|---|---|---|
| Home | 单行频道导航、全部分类下拉、搜索入口、推荐 / 关注 / 直播频道、分页混合信息流、短视频内容架 | 页面与基本加载逻辑存在；推荐排序质量、真实直播、投屏和扫码仍未验收 / 未实现 |
| Shorts | video_player 播放、点赞、评论、收藏、详情入口 | 页面逻辑存在；需要真机播放生命周期、弱网恢复、预加载和双账号权限验收 |
| Create | 短视频、长视频、图文、文字、音频、合集、草稿入口；媒体上传和草稿代码存在 | 发布与草稿代码存在；“开启直播”明确显示开发中，尚无直播推流 / 播放系统 |
| Messages | 通知、私聊 / 群聊、消息分页、发送、已读位置相关代码 | Repository 存在；缺少双账号 Realtime、重连、推送、拉黑 / 举报和消息媒体完整验收 |
| Profile | 资料编辑、头像上传、获赞 / 关注 / 粉丝 / 互关、作品区、全部功能、退出登录 | 主要页面能力存在；需要账号隔离、数据权利、设备上传边界和统计规模验收 |

### 3.1 游客与登录

已读取 `app_router.dart`、`main_shell.dart`、`auth_service.dart`、`auth_dialog.dart` 及 guest navigation 测试：

- GoRouter 默认进入 `/home`，五个主页面都在 StatefulShellRoute 中。
- 没有全局 AuthGate 阻断整站。
- `requireSignIn()` 使用可关闭的 Dialog，关闭后返回 false。
- 目前 AuthService 实现邮箱 / 密码登录、邮箱注册、密码重置、更新密码和退出登录。
- 目前未实现手机一键登录、第三方授权登录、无邮箱密码登录和实名认证流程。
- 自动化测试验证访客能打开五个主导航页并关闭登录弹窗；尚不能替代 Android / iOS 真机邮件验证深链、会话过期和账号切换验收。

## 4. 内容与媒体生命周期

- FeedRepository 从 posts / post_media 等数据源读取内容，支持分页、关注、点赞、收藏、评论和附近内容查询。
- Create 页面已有视频、图片、音频选择、媒体上传、草稿和作品合集代码。
- Storage 中 `post-media` 为私有 bucket；当前生产有 2 个对象。
- 生产 `post-media` 的 `file_size_limit` 与 `allowed_mime_types` 均为 NULL，即没有 bucket 级大小上限和 MIME 白名单配置。
- 生产 `avatars` 为公开 bucket，当前 0 个对象；其 bucket 级大小上限和 MIME 白名单也为 NULL。
- 生产 `product-media` 为公开 bucket，限制 10 MiB，并允许 JPEG / PNG / WebP。
- 先前只读审计发现生产私有媒体读取 helper 只校验主媒体路径，没有覆盖 `posts.thumbnail_url` / `post_media.thumbnail_path`；候选修复迁移尚不能视为生产已应用。
- 必须在隔离环境验证主图、缩略图、草稿、删除、签名 URL、访客 / 作者 / 其他用户的完整访问矩阵，再形成单独生产变更计划。

## 5. 商城、订单、支付与售后

### 5.1 客户端当前链路

- ShopRepository 支持商品、分类、搜索、购物车、数量和移除。
- 路由包含商城、商品详情、购物车、结算、订单、地址、卖家商品 / SKU / 订单和售后页面。
- OrderRepository 创建订单时调用 `checkout-create-order`，随后调用 `order-finalize-pricing` 获取最终报价。
- 当前结算页面没有调用 `payment-intent-create`，也没有调用支付服务商 SDK / Checkout URL；创建订单和最终报价不等于支付成功。
- 退款 Repository 调用 `customer-request-refund`，退款申请不等于服务商实际退款。

### 5.2 生产部署核验

本次 Supabase 只读清单返回 5 个 ACTIVE Edge Functions：

- `seller-orders`
- `checkout-cancel-order`
- `order-after-sales`
- `checkout-create-order`
- `customer-request-refund`

仓库虽有 `payment-intent-create`、`airwallex-webhook`、`order-finalize-pricing` 源码，但它们不在本次生产部署清单中。结算客户端调用的 `order-finalize-pricing` 未见于当前部署清单，因此最终报价链路存在明确的生产集成缺口。支付意图函数源码本身明确返回 `payment_ready: false`，并注明未配置支付服务商，不会授权或扣款。

Airwallex Webhook 源码包含签名校验、时间窗口、事件去重和状态映射逻辑，但没有生产部署证据，也没有沙盒收款 / 退款的端到端证据。当前不能对外宣称 LikeDo 已支持真实支付或真实退款。

### 5.3 全球商城仍需完成

- 目标国家 / 地区的商户资格、支付方式和结算币种。
- 币种精度、税费、运费、关税、折扣、报价有效期和地区舍入规则。
- SKU 库存预留、并发下单、取消、超时释放和订单幂等。
- 支付授权 / 扣款、失败 / 取消、Webhook 验签与重放保护、对账。
- 全额 / 部分退款、服务商退款调用、异步回调和账本核对。
- 退货物流、收货验收、争议处理、库存恢复和卖家履约。

在这些环节完成之前，商城可作为代码与测试中的集成候选，不可视为全球可运营的完整支付商城。

## 6. Supabase 生产迁移与 schema 对照

本次重新读取生产迁移登记，并与 GitHub main 的迁移目录逐版本比较：

- 仓库迁移文件：61 个。
- 生产迁移登记：35 条。
- 26 个仓库迁移版本未出现在生产迁移登记中。
- 生产登记版本全部能在仓库当前迁移目录找到。
- 缺少迁移登记不等于对应数据库对象一定不存在；部分对象可能由手工变更或其他迁移创建，必须逐项核对。

本次确认未出现在生产的候选迁移主题包含：订单库存预留、售后与退款强化、支付事件账本、支付意图、最终报价、SKU 约束、草稿、多媒体草稿、作品合集、卖家履约、每成员消息已读位置、音频草稿 schema 协调、内容分类、互关统计、附近位置隐私、会话摘要等。

本次只读 SQL 对指定关键函数做了存在性检查。在被检查的函数中，生产当前返回了 `customer_request_refund(uuid,uuid,uuid,numeric,text,text)`；没有返回候选 `create_payment_intent`、`apply_verified_payment_provider_event`、`link_payment_transaction_to_intent`、`get_profile_mutual_following_count`、`get_conversation_summaries`、`seller_update_order_fulfillment`、`save_post_collection` 或最终报价函数。必须结合完整函数签名与迁移内容继续逐项复核，不能只凭函数名批量补建。

## 7. 当前明确的产品缺口

| 优先级 | 领域 | 缺口 |
|---|---|---|
| P0 | 支付 | 生产最终报价函数未部署；没有已确认的支付意图 / Airwallex Webhook 生产部署；客户端未完成支付发起链路 |
| P0 | 生产数据库 | 26 个迁移版本缺少生产 ledger 登记；需逐版本比对对象，不得直接 db push 或补写 ledger |
| P0 | 媒体权限 | 私有媒体缩略图授权路径与 bucket 限制需要修复并做真实 Storage 验证 |
| P0 | 账号安全 | Supabase Auth 的 Leaked Password Protection 曾被安全顾问标记为关闭；需要单独配置评估与授权 |
| P1 | 直播 | 当前只有入口和直播内容频道基础，没有直播推流、播放、实时互动、审核和运营后台 |
| P1 | 广告 / 创作者收益 | 仓库当前没有广告投放、曝光 / 点击 / 观看统计、广告审核或创作者分成实现 |
| P1 | 消息 | 需要双账号 Realtime、断线重连、推送、拉黑 / 举报、媒体消息完整验收 |
| P1 | 全球化 | 当前本地化只接受 zh / en；全球税务、物流、币种和地区支付规则尚未完成 |
| P1 | 未成年人 | 需要年龄分层、地区规则、内容推荐 / 私信 / 直播限制与监护 / 申诉流程 |
| P2 | 登录 | 手机、第三方登录和实名认证的服务商与地区方案尚未确定和实现 |
| P2 | 平台能力 | 投屏和扫码目前为占位提示；需要确认产品范围后再实现 |

## 8. 下一阶段完整交付顺序

1. **先修生产与候选代码之间的阻断差异**：逐项迁移对照、媒体授权 / bucket 限制、最终报价函数和 Auth 安全配置评估。
2. **完成内容 / 社交闭环**：访客、用户 A、用户 B、作者四种身份的读写矩阵；发布、上传、点赞、评论、关注、收藏、删除和账号切换。
3. **完成消息闭环**：双账号建会话、发送、Realtime、重连、分页、已读 / 未读、通知和权限隔离。
4. **完成商城闭环**：商品 / SKU、库存、地址、订单、报价、取消、物流、售后、支付沙盒、Webhook、退款沙盒和对账。
5. **建设直播与广告创作者体系**：先完成产品规则、权限、数据模型和审核流程，再做实时音视频与分成结算。
6. **全球化和未成年人保护**：按市场清单逐个完成支付、税务、物流、语言、年龄和内容策略。
7. **真机验收**：Android 与 iOS 分别完成注册 / 验证 / 登录 / 退出、媒体发布、播放、消息、商城和异常网络流程。

每个模块的交付记录必须分别标明：源码完成、自动化通过、隔离环境通过、生产已部署、真机通过。没有证据的状态一律标为待验收。

## 9. 当前 CI 状态

截至本审计写入时，PR #69（购物车防重复提交）仍在运行：

- Analyze：成功。
- Flutter tests with coverage：成功。
- Android NDK 准备：成功。
- Android Debug APK build：进行中。
- Release APK 与后续步骤尚未开始。
- 因此 PR #69 尚不能判定完整 CI 通过，也没有合并。

## 10. 安全边界

- 本次只读查看 GitHub、Supabase schema / migration ledger / Storage bucket 元数据 / Edge Function 清单。
- 没有生产 DDL / DML、迁移应用、ledger 修复、Storage 配置修改、Auth 配置修改、Edge Function 部署、真实订单、扣款或退款。
- 后续任何生产写操作都必须先提交具体变更内容、影响范围、回滚方案，并取得单独明确批准。
- 本次没有访问用户 Mac、本地模拟器或实体设备；不得把 GitHub CI 描述为用户本地真机验收。


---

## 11. 2026-12-19 夜间复核补充（以本节为准，覆盖上文过时状态）

**复核时间：** 2026-12-19 22:53（UTC+8）  
**当前 main：** `7efecf56e92d3b4d8017544c3b12eae2666252cd`

### 11.1 PR #69 已完成合并与完整 CI

PR #69「防止商品详情页重复加入购物车」已于本次复核前合并，合并提交为：

- `7efecf56e92d3b4d8017544c3b12eae2666252cd`
- GitHub PR #69：`https://github.com/Binn-Luo/likedo-app/pull/69`

PR #69 的完整自动化结果已重新读取，全部成功：

- Flutter analyze：成功。
- Flutter tests with coverage：成功。
- Android Debug APK：成功。
- Android Release APK：成功。
- Android emulator launch smoke test：成功。
- iOS simulator build：成功。
- iOS simulator launch and screenshot：成功。

这代表 GitHub 托管 CI 中的构建与模拟器启动检查通过；不代表用户本地 Mac 或实体 Android / iPhone 已验收。

### 11.2 本次直接复核的代码链路

重新读取 main 中以下源码：`app_router.dart`、Home、Create、Nearby、Shorts、Messages、Profile、Shop、Checkout、ShopRepository、OrderRepository、FeedRepository、CreateDraftRepository、MessagesRepository，以及支付相关 Edge Function 源码。

- **路由 / 游客：** 五个主导航仍由 StatefulShellRoute 承载；未发现全局 AuthGate 阻断游客浏览。登录仍通过可关闭弹窗按需触发。
- **首页：** 已有分页信息流、推荐 / 关注 / 直播 / 附近频道、分类筛选和互动入口；点击商城频道会通过 `/shop` 路由打开现有 `ShopScreen`，其中已有分类、商品目录、搜索、商品详情、购物车和商家中心入口。首页文件中另有一段“商城正在接入”的备用状态文案，但当前频道点击逻辑直接导航到 `/shop`，该备用分支不是正常点击路径。商城业务仍需验证生产商品数据、SKU、库存、下单和报价。投屏、扫码仍是占位提示。
- **创作：** 短视频、长视频、图文、文字、音频、合集、草稿有对应入口或代码；发布代码包含媒体上传、帖子插入、媒体元数据写入和失败清理。直播入口仍明确提示开发中。该链路仍需在隔离 Supabase 与真实设备验证上传、签名 URL、失败回滚、草稿恢复和账号切换。
- **附近：** 有一次性请求大致位置、降精度坐标、附近帖子分页和权限提示代码；尚需真实设备权限与数据库隐私矩阵验收。
- **短视频：** 有 video_player 播放、点赞、评论、收藏等实现；尚需弱网、切换页面、前后台生命周期、连续滑动和真实设备验证。
- **消息：** 有私聊 / 群聊、消息发送、Realtime 订阅和已读位置相关代码；生产缺少候选会话摘要 RPC / 每成员已读位置字段时，会回退到旧查询路径。尚无双真实账号的完整端到端证据。
- **个人页：** 有资料编辑、头像上传、获赞 / 关注 / 粉丝 / 互关、作品筛选、全部功能入口和退出登录；部分快捷入口仍只显示“功能正在接入”，数据隔离仍需双账号验收。
- **商城：** 有商品目录、SKU、购物车、地址、订单、卖家商品 / 订单和售后页面 / Repository；但首页商城频道没有连接商品目录，结算创建订单后会尝试最终报价，报价未完成时只显示估算金额 / 暂不可付款。
- **支付：** 当前 CheckoutScreen 仅调用创建订单和最终报价；没有调用 `payment-intent-create`，没有拉起支付 SDK / 服务商收银台。候选支付意图函数源码明确返回 `payment_ready: false`。不能称为支付闭环。
- **退款：** 当前客户端申请退款不等于支付渠道已发起退款；生产退款函数当前仍明确不代表服务商退款已经开始。

### 11.3 Supabase 生产 schema 重新只读核对

本次重新读取项目状态、public schema 表清单、列信息和指定函数名，并读取生产 Edge Function 清单。项目状态为 `ACTIVE_HEALTHY`，PostgreSQL 17。

当前 public schema 直接返回的业务表为 26 张，包含 profiles、posts、comments、follows、messages、notifications、post_media、products、product_variants、cart_items、orders、order_items、payment_transactions、refund_records、customer_addresses、order_shipments、order_return_requests 和审核相关表。

本次指定对象核验结果：

- 生产没有 `post_drafts`、`post_draft_media`、`post_collections`、`post_collection_items`、`post_locations`、`payment_intents`、`payment_provider_events`、`commerce_currency_metadata`、`commerce_tax_rules`、`commerce_shipping_rates`、`commerce_product_tax_categories` 等候选表。
- 生产 `posts.category`、`order_items.tax_category_snapshot`、`conversation_members.last_read_at` 等本次指定列未返回。
- 本次指定函数名检查没有找到 `create_payment_intent`、`apply_verified_payment_provider_event`、`link_payment_transaction_to_intent`、`get_profile_mutual_following_count`、`get_conversation_summaries`、`seller_update_order_fulfillment`、`save_post_collection` 和最终报价函数。
- 当前生产 ACTIVE Edge Functions 仍为 5 个：`seller-orders`、`checkout-create-order`、`customer-request-refund`、`checkout-cancel-order`、`order-after-sales`。仓库的支付意图、Airwallex Webhook、最终报价函数没有生产部署证据。

以上为本次直接只读结果；迁移 ledger 缺失不能单独证明 schema 对象缺失，反之亦然。所有差异仍需逐个核对候选迁移 SQL、实际对象定义、权限和依赖后，才能提出生产迁移方案。

### 11.4 当前完整交付判断

**当前项目是有相当多前端与后端候选实现的开发中产品，不是可上线的完整全球社交商城。**

本轮新增确认的阻断项：

1. 商城页面与商品目录代码、路由已存在，但全球交易配置、生产 schema 对齐、真实商品 / SKU / 库存 / 报价闭环尚未验收。
2. Checkout 未接通支付意图与支付服务商，生产没有支付意图 / Webhook 部署。
3. 生产缺少草稿、合集、附近位置、税务 / 运费配置、支付意图 / 事件等多组候选数据对象。
4. 直播推流 / 播放模块不存在；创作直播入口尚未实现。
5. 广告投放、曝光 / 点击 / 观看统计、审核与创作者分成当前没有完整源码模块。
6. 投屏、扫码仍为占位功能。
7. 媒体上传和读取仍需隔离环境及真实 Storage 对象访问矩阵验收。
8. 消息、账号切换、内容权限和个人数据需要双账号 / 多角色端到端验收.

### 11.5 下一批开发顺序（按完整业务闭环，不再做孤立小修）

1. **商城入口到商品目录闭环：** 首页商城频道、商品分类 / 搜索、商品详情、SKU、购物车和库存状态统一接通，并补充路由与 Widget / Repository 测试。
2. **媒体发布闭环：** 草稿、媒体上传、私有对象读取、缩略图、发布事务清理、帖子播放统一验证；先在隔离环境补齐权限和存储约束。
3. **社交与消息闭环：** 访客 / 用户 A / 用户 B / 作者四种身份，完整覆盖点赞、评论、关注、收藏、私信、Realtime、已读、账号切换和权限拒绝。
4. **商城报价与支付闭环：** 先补齐全球币种、税、运费、正式报价与过期策略，再接入支付渠道沙盒、Webhook、对账、退款沙盒；未完成前继续明确禁止真实付款。
5. **直播 / 广告：** 先定产品规则、审核与未成年人安全、数据模型、权限和运营流程，再做实时音视频与创作者收益系统。

### 11.6 操作边界

本次只读取 GitHub 与 Supabase 生产信息，并合并了 PR #69 的客户端代码。没有对生产 Supabase 执行 DDL / DML、迁移、Storage / Auth 配置变更或 Edge Function 部署；没有创建真实订单、收款或退款；没有访问用户本地 Mac 或实体设备。后续生产写操作仍需单独明确批准。


**审计更正：** 经再次逐行核对 `HomeScreen._selectChannel(5)` 与 `app_router.dart`，商城频道点击确实执行 `context.push('/shop')`，路由目标是 `ShopScreen`。因此，不能将首页商城入口描述为不可用或未连接商品目录；之前的相关描述已在本补充中更正。