# LikeDo 架构与交付审计（第一阶段基线）

审计日期：2026-12-16（UTC+8）  
审计分支：`integration/likedo-release-candidate-20261215`  
审计提交：`2ddc017ee21c1b7d9cf361947ce3bdfaabfdca6f`  
仓库：`Binn-Luo/likedo-app`  
PR：[#24](https://github.com/Binn-Luo/likedo-app/pull/24)

> 本文记录本轮已直接读取的仓库与 Supabase 证据。它是第一阶段基线，不代表完整代码审查、渗透测试或上线验收。任何未读取或未执行的项目均明确标记为待核验。

## 1. 当前交付基线

- PR #24：Open、Draft、未合并；GitHub 报告 `mergeable=false`。
- PR head：`2ddc017ee21c1b7d9cf361947ce3bdfaabfdca6f`；base：`main`。
- PR 当前包含 540 commits、93 changed files。这个规模已经不适合继续无审查地叠加功能，应先厘清依赖、基线和可验证的交付切片。
- 不执行合并、force-push 或关闭 PR。
- 仓库为私有仓库；本轮没有修改仓库可见性。

## 2. 产品基准

以下为已确认的产品要求，后续架构和验收不得擅自改变：

- 全球市场；首版简体中文与 English，预留更多语言。
- 五个底部主页面：Home、Shorts、Create、Messages、Profile。
- 首页频道顺序：全部、推荐、关注、直播、附近、商城；商城不增加底部导航。
- 游客可浏览五个主页面及允许公开展示的内容。
- 登录/注册是可关闭的独立弹窗；发布、点赞、评论、关注、私信、收藏、购物车写入、下单和售后等需要身份的操作才要求登录。
- 商城与支付属于第一阶段范围。
- 未成年人保护按用户所在地区适用法律法规落实。

产品基准来源：`LikeDo_总产品规划与开发主文档_v1.0.md`、`LikeDo_开发进度.md` 和用户已确认的产品决定。

## 3. 客户端架构现状

### 3.1 已直接读取的结构

- Flutter 客户端，`pubspec.yaml` 声明 Dart SDK `>=3.5.0 <4.0.0`。
- `lib/app` 管理应用组合、GoRouter 路由、五分支 StatefulShell 和主导航。
- `lib/core` 管理 Auth、配置、本地化和主题。
- `lib/features` 按 home、shorts、create、messages、profile、shop、settings、auth 分模块。
- `lib/shared` 放共享组件与工具。
- `supabase/migrations` 与 `supabase/functions` 分别保存候选数据库迁移和 Edge Function 源码。
- `test/` 已有模型、Repository、局部组件和状态控制器测试文件。

### 3.2 认证与游客路由

已读取 `lib/main.dart`、`lib/app/app_router.dart`、`lib/app/main_shell.dart`、`lib/core/auth/auth_service.dart`、`lib/shared/widgets/auth_dialog.dart`：

- 应用默认进入 `/home`，五个主页面均在 StatefulShellRoute 中。
- 路由 redirect 只处理密码恢复流程，没有全局 AuthGate。
- `requireSignIn()` 通过可关闭 Dialog 请求登录；弹窗关闭返回 false。
- AuthService 提供邮箱密码登录、注册、重置密码、更新密码和退出登录。
- 主导航五项为 Home、Shorts、Create、Messages、Profile。
- 本轮仅做源码阅读，没有运行设备或端到端测试；因此这里只能判定“代码结构符合游客优先设计”，不能判定邮箱回调、登录、退出、账号切换等已在真实设备通过。

### 3.3 文档不一致

仓库根目录 `README.md` 仍把当前项目描述为早期“clean foundation scaffold”，称消息、商城、媒体上传等尚待实现；但同一候选分支已经存在相应 feature 模块、Repository、页面和测试文件。README 与当前候选代码状态不一致，需要后续更新，避免开发者按错误基线继续工作。

## 4. GitHub CI 现状

针对当前 head SHA 查询到：

- Push workflow run：#851，结论 `failure`。
- `validate` 与独立 runner availability probe 均失败。
- 两个失败 job 的 `steps=null`、`logs_url=null`；iOS simulator build 与 Android emulator smoke test 被跳过。
- 因此没有 Analyze、Flutter Tests、Android Build 或 iOS Build 的有效结果。不能把本次 CI 失败归因于 Flutter 源码，也不能将其视为通过。
- 当前 workflow 文件包含 runner probe、Flutter pub get、analyze、test、Android NDK / APK build、iOS simulator build、Android emulator smoke test 和诊断 artifact 上传步骤；但 run #851 没有暴露任何步骤，诊断上传是否执行也无法确认。

**交付状态：CI 验证阻塞，代码质量结论待取得可用 runner 与日志后再作出。**

## 5. Supabase 生产环境快照（只读）

本轮直接读取项目元数据、迁移登记、Edge Function 清单和开发分支列表：

- 项目 `fjrqkucfylfxmsyvvfvq`，状态 `ACTIVE_HEALTHY`，区域 `ap-northeast-2`，PostgreSQL 17.12。
- 生产迁移登记：35 条。
- 当前生产 Edge Functions：5 个，分别为：
  - `seller-orders` ACTIVE v2，JWT required
  - `checkout-create-order` ACTIVE v1，JWT required
  - `customer-request-refund` ACTIVE v2，JWT required
  - `checkout-cancel-order` ACTIVE v1，JWT required
  - `order-after-sales` ACTIVE v4，JWT required
- 当前没有 Supabase development branches。
- 本轮没有执行 SQL 写入、DDL、DML、迁移应用、函数部署、订单操作或支付操作。

### 5.1 仓库候选迁移与生产登记不能混为一谈

PR #24 的变更文件包含以下候选迁移主题：订单库存预留与取消/过期释放、售后数量保护、退款申请、支付事件账本、支付意图、最终报价、支付意图与交易关联、SKU 必选、草稿、多媒体草稿、作品合集、购物车读取下架商品、卖家履约原子事务等。

生产迁移登记中存在较早的商城基础迁移，但没有这些候选迁移文件对应的版本登记。**候选迁移文件存在，不代表生产已应用。** 每个迁移都必须逐项核对 SQL 内容、生产 schema/function/policy 现状和迁移登记，不能按文件名推断线上能力。

### 5.2 支付与退款边界

- 生产函数清单没有 `payment-intent-create` 或 `airwallex-webhook`。
- 已部署的 `checkout-create-order` 是订单创建入口，不等于真实支付收款。
- 已部署的 `customer-request-refund` 是退款申请入口；此前生产源码审计已确认响应 `provider_refund_started: false`，不代表已向支付渠道发起退款。
- 支付渠道授权/扣款、Webhook 验签与事件闭环、真实退款和退款回调仍是上线阻断项。

## 6. 已知高风险业务断点（需按证据继续逐项复核）

以下问题来自本项目此前对候选代码和生产后端的只读审计，列入本轮总审计的待处理清单：

1. **SKU 约束：** 生产 checkout RPC 与候选版本存在差异；变体商品必须选择 SKU 的保护迁移尚未证明已部署。必须先解决再开放真实结账。
2. **支付：** 没有生产支付意图与支付渠道 Webhook；候选支付代码尚未通过渠道沙盒端到端验证。
3. **退款：** 生产退款申请不调用支付渠道退款 API；退款申请、退货申请、订单商品行之间缺少完整关联。
4. **售后与库存：** 商家接受退货申请不等于收到退货、验货、退款或库存重新入库；需要独立退货物流与验收流程。
5. **履约：** 生产卖家订单函数没有送达确认动作或可信物流 Webhook；候选原子履约 RPC 尚未部署或隔离验证。
6. **多包裹：** 当前每个卖家每个订单只有一条 shipment 记录，不能完整表达同一卖家拆分多个包裹。
7. **库存流水：** 需要核对完整库存账本、并发和回滚策略；不能仅依赖页面显示库存。
8. **权限：** RLS 目录开启不等于角色矩阵通过；必须覆盖 anon、两个不同用户、seller、service_role 的正反向访问测试。
9. **全球交易：** 税、运费、币种精度、支付资格、卖家准入、地区消费者权益和未成年人规则需要逐地区配置与审查。

## 7. 测试覆盖现状

- PR #24 变更清单包含若干 Flutter 单元测试文件，覆盖模型映射、Repository、货币格式、认证弹窗和 Tab 刷新等局部逻辑。
- 本轮没有成功运行 Flutter Analyze / Tests / Build。
- 变更清单中没有与新增支付 Webhook、退款执行、订单并发履约 RPC 对应的完整集成测试证据。
- 没有 Supabase 隔离开发分支；不能在生产上用真实订单、退款或库存写入来代替测试。
- 没有真实支付沙盒、承运商 Webhook、Android/iOS 真机验收证据。

## 8. 本轮审计结论

当前项目已有可辨识的模块化 Flutter 架构、五页导航、游客优先路由、认证弹窗、商城与社交功能候选代码，以及相当数量的数据库迁移和服务端函数。

但当前不能认定为可发布版本，原因不是简单的“还差几个页面”，而是交付证据链不完整：

- Draft PR 尚未整合到 main；
- PR 规模过大且 mergeable=false；
- README 与候选代码状态不一致；
- 候选迁移与生产数据库版本有差异；
- 生产缺少真实支付与退款执行链；
- CI runner 无有效日志；
- 集成、权限、并发、沙盒和真机测试缺失。

## 9. 后续审计与修复顺序

### 阶段 A：冻结基线与代码盘点
1. 按模块列出页面、Repository、数据模型、路由、权限入口和服务端依赖。
2. 对照 main 与 PR #24，识别堆叠分支依赖、重复实现、冲突和过期文件。
3. 逐项标注：已写代码、已运行测试、CI 已通过、生产已部署、设备已验收。禁止跨级标记。

### 阶段 B：身份、访客和内容安全
1. 游客浏览五页面、公开内容读取、登录弹窗关闭与原操作恢复。
2. 登录、注册、邮箱验证、深链、密码重置、退出、会话过期和账号切换。
3. Posts、comments、likes、follows、bookmarks、messages、Storage 的角色权限矩阵。
4. 举报、屏蔽、审核、申诉与未成年人安全入口。

### 阶段 C：商城核心交易
1. 商品/SKU/购物车价格和库存一致性。
2. 地址、最终报价、税费、运费、币种精度。
3. 服务端订单创建、库存预留、取消、超时释放和幂等。
4. 支付渠道资格、沙盒支付、Webhook 验签、重复/乱序事件和对账。
5. 售后、退货物流、验收、退款执行与库存流水。
6. 多卖家、多包裹、发货、送达和父订单状态聚合。

### 阶段 D：内容与社交功能
逐项核对 Home、Shorts、Create、Messages、Profile、Collections、通知的真实数据路径、分页、刷新、错误恢复、媒体访问和账号隔离。

### 阶段 E：工程交付
1. 恢复 GitHub Actions 可用日志。
2. Analyze、单元测试、集成测试、Android/iOS 构建。
3. Android/iOS 真机验收。
4. 更新 README、开发进度和 PR 描述。
5. 只有在依赖、审查、CI、后端部署状态和设备验收均清楚后，才讨论 PR 合并。

## 10. 安全边界

在用户另行明确批准前：
- 生产 Supabase 只读；
- 不应用迁移、不部署 Edge Functions、不更改 Auth/RLS/Storage；
- 不创建收费 Supabase 分支；
- 不执行真实订单、支付、退款、库存或发货操作；
- 不合并 PR #24，不 force-push，不更改仓库可见性。

---


## 11. 已部署生产 Edge Function 源码复核（本轮重新读取）

以下内容来自 Supabase 当前生产函数源码，不是根据仓库候选代码推断：

| 函数 | 生产版本 | 当前确认能力 | 明确未覆盖 |
|---|---:|---|---|
| `checkout-create-order` | ACTIVE v1 | 校验 JWT；从已验证用户取得 customer_id；调用服务端 `checkout_create_orders`；响应 `pricing_status: estimate_only` | 真实支付、最终报价保证、SKU 变体保护是否部署 |
| `checkout-cancel-order` | ACTIVE v1 | 校验 JWT；从已验证用户取得 customer_id；调用取消订单 RPC | 不负责支付渠道退款 |
| `customer-request-refund` | ACTIVE v2 | 校验 JWT；调用退款申请 RPC；响应明确包含 `provider_refund_started: false` | 不调用支付服务商退款 API，不代表退款已发起或成功 |
| `order-after-sales` | ACTIVE v4 | 客户/卖家列表、客户创建售后申请、卖家接受/拒绝；卖家更新使用 `request_status='submitted'` 条件保护 | 无退货包裹、退货物流、签收验货、退款批准/执行、库存恢复和售后关闭动作 |
| `seller-orders` | ACTIVE v2 | 校验 JWT；从已验证用户取得 seller_id；订单列表、备货、发货；列表读取最多 200 条订单行 | 无分页；无 mark_delivered；无物流 Webhook；备货/发货/父订单聚合是多个 REST 请求，不是同一事务 |

### 11.1 生产与候选代码差异

- 仓库候选 `seller-orders` 已改为调用 `seller_update_order_fulfillment` 事务 RPC，但生产仍为 v2 旧实现。候选迁移未应用、Edge Function 未部署。
- 生产函数清单没有 `payment-intent-create` 与 `airwallex-webhook`。候选代码存在不代表生产可创建真实支付会话或接收支付渠道事件。
- 生产售后函数仍只覆盖申请与商家初审；卖家接受申请不等于退款、退货完成或库存返还。
- 生产订单取消与退款申请函数均通过 JWT 验证后使用服务端密钥调用数据库 RPC；函数从认证用户身份推导 customer_id，不信任请求体中的用户 ID。

### 11.2 生产操作边界

本次仅读取生产函数清单与源码，没有调用任何函数业务动作，没有创建订单、取消订单、发货、售后或退款，也没有部署候选函数。


## 12. 仓库文档去重与清理（2026-12-16）

本轮按“删除重复、过期、失效文档，不删除产品功能代码、数据库迁移、配置和测试”的原则清理集成分支。

- 保留唯一产品基准：`LikeDo_总产品规划与开发主文档_v1.0.md`。
- 保留唯一详细进度记录：`LikeDo_开发进度.md`。
- 保留当前架构与交付审计：本文件。
- 保留 Airwallex 主体资格专题说明：`docs/airwallex-mainland-entity-readiness.md`。
- 保留生产 Supabase 只读 Schema Snapshot：`docs/supabase/production-schema-snapshot-2026-12-15.json`。
- 删除重复的 `docs/LIKEDO_MASTER_PLAN.md`（其产品规划与历史状态记录已由产品基准、开发进度和本审计分别承接）。
- 删除过期的 `docs/BUILD_PLAN.md`（仍停留在早期 Milestone 0/1，与当前模块现状不一致）。
- 删除失效的 `docs/LOCAL_INSTALL_NOTES.md`（引用旧的本机清空安装流程）。PR 同时从候选分支移除了原先存在于 main 的 `install_clean_on_mac.sh`；该脚本会对 `/Volumes/external/LikeDo` 执行 `rm -rf` 且不创建备份，存在误删本地项目风险，因此不再保留。
- 删除重复摘要 `docs/PRODUCT_BASELINE.md`（内容已纳入唯一产品基准文档）。
- 更新根目录 `README.md`，准确说明当前 Flutter 模块、候选分支、生产部署边界和验证状态。
- 本轮不删除任何 `lib/` 客户端功能文件、`test/` 测试文件、`supabase/migrations/` 候选迁移、`supabase/functions/` 候选函数、Android/iOS 平台配置或生产 Schema Snapshot。
