# LikeDo 开发进度

> 本文件是仓库内的事实进度记录。状态以 GitHub Commit、Pull Request、Actions 和 Supabase 实际结构为准，不以口头计划代替交付。

## 最新进度快照（2026-12-17）

> 本节优先于下方较早日期的历史记录；旧 PR / CI 描述作为历史保留，不代表当前状态。

### GitHub 主分支
- PR #29 已合并：设置页退出登录增加二次确认；取消后保留在设置页，退出异常显示本地化提示。合并提交 `2daa144836f5e76f8281df27c5edc4d971863a3a`，主分支 CI 正在复验。
- PR #24 已合并到 `main`，merge commit：`de1e19bb74d7b3fb306610899ac7f74575495553`。
- Node.js 20 弃用警告对应的 Actions 已升级：checkout v5、upload-artifact v6、download-artifact v6。
- Android emulator smoke 脚本语法已修复，启动等待上限设为 900 秒。修复提交：`243e2d72ba304f07eb601170fae9326739d48d38`。
- 对应 CI run `49978286627`：Analyze 与 Flutter tests 已通过；Android Debug APK 构建仍在运行，Android emulator smoke 尚未得到最终结论。
- Actions 版本升级单独验证 run `49959710807` 已成功。
- 最新生产差异审计文档：[`docs/supabase/PRODUCTION_RUNTIME_GAP_AUDIT_2026-12-17.md`](docs/supabase/PRODUCTION_RUNTIME_GAP_AUDIT_2026-12-17.md)。

### Supabase 生产数据库（只读核验）
- 生产迁移登记 35 条；仓库有 52 个迁移文件，其中 17 个版本未出现在生产迁移登记。
- **迁移登记差异不等于所有对象都缺失。** 生产已存在部分 checkout / after-sales 对象，必须按实际 schema 和函数逐项对账，禁止批量重放。
- 已确认缺失：支付意图、支付事件、最终报价、币种精度、税费、运费、作品草稿、多媒体草稿、作品合集相关表；以及 `conversation_members.last_read_at`。
- 已确认缺失的数据库函数：`create_payment_intent`、`finalize_order_pricing`、`apply_verified_payment_provider_event`、`link_payment_transaction_to_intent`、`seller_update_order_fulfillment`、`save_post_collection`。
- 生产 Edge Functions 当前仅有 `order-after-sales`、`customer-request-refund`、`seller-orders`、`checkout-cancel-order`、`checkout-create-order`。候选源码中的 `order-finalize-pricing`、`payment-intent-create`、`airwallex-webhook` 未部署。
- 当前结论：订单创建有部分生产能力；最终报价、真实支付、支付 Webhook、逐成员群聊已读、草稿和合集不能标记为生产可用。
- 生产数据库保持只读：没有执行迁移、DDL、DML、Auth 设置修改或 Edge Function 部署；没有创建订单、支付或退款。

### 下一阶段优先级
1. 等待并验收 run `49978286627` 的 Android APK 与模拟器 smoke 结果。
2. 在隔离环境验证未登记迁移，先完成 schema/function/policy/grant 依赖对账，再决定生产迁移顺序。
3. 选择并确认支付服务商与商户主体适用地区，再实现沙盒支付、Webhook 和退款闭环；未确认前不接入真实扣款。
4. 完成逐成员已读、草稿、合集等候选后端迁移与 Flutter 功能的端到端验证。
5. 不将 GitHub 合并、CI 成功或源码存在等同于生产部署或设备验收。


最后更新：2026-12-16（UTC+8）

## 当前产品基准

- 全球市场；首版简体中文与 English。
- 底部五个主导航：Home、Shorts、Create、Messages、Profile。
- 游客可以浏览五个主页面及公开内容；发布、点赞、评论、关注、收藏、私信等账号操作才要求登录。
- 商城和支付属于第一阶段，不延期到后续大版本。
- 按地区法律法规落实未成年人保护。
- 当前客户端：Flutter；后端：Supabase。
- 旧 SwiftUI 客户端已废弃，不作为新工程代码基础。

## 已有代码与验证证据

| 模块 | 当前状态 | 证据 / 说明 |
|---|---|---|
| Flutter 2.0 工程骨架 | 已存在 | 私有仓库 `Binn-Luo/likedo-app` |
| 简体中文 / English 切换 | 已实现 | Profile → Settings → Language；用户已在本地构建安装确认 |
| Supabase 初始化配置 | 已实现基础接入 | 通过 dart-define 注入 URL 与 Publishable Key |
| 登录 / 注册弹窗 | 已实现代码，待设备验收 | PR #1；支持关闭、邮箱密码校验、邮箱验证提示 |
| 游客浏览边界 | 已实现基础路由与权限策略 | 不使用全局 AuthGate；公开内容可匿名读取 |
| 退出登录入口 | 已实现并合并，待设备验收 | Settings 内展示；PR #29 增加二次确认与本地化错误提示 |
| Android / iOS 登录回调 scheme | 已配置代码，待设备验收 | `com.example.likedo://login-callback` |
| 登录基础 CI | 已通过 | Actions run `49104388183`：Analyze、Test、Android Debug APK 均成功 |
| 首页 Supabase 内容流 | 基础代码已实现，CI 通过，待设备验收与 UI 完善 | PR #2；分页、下拉刷新、公开内容读取、私有媒体签名 URL |
| Shorts 沉浸式视频流 | 播放与互动基础已实现，最新 CI 验证中 | PR #3；竖屏 PageView、循环播放、暂停 / 继续、点赞 / 取消点赞、收藏 / 取消收藏、评论列表与发送、静音控制 |
| Create 发布闭环 | 首轮发布流程已接入，待 CI 与设备验收 | 支持文字、图文、短视频、长视频；登录拦截、私有媒体上传、帖子与媒体元数据写入、公开 / 关注者 / 私密可见性 |
| Messages 私聊 / 群聊 / 通知 | 私聊、群聊和互动通知首轮已接入，待 CI 与设备验收 | PR #6；会话列表、按用户名发起私聊、创建群聊、消息发送、实时新消息、进入会话自动标记已读；通知读取与已读操作保留 |
| Profile 完整个人中心 | 个人资料、社交统计和作品分类首轮已接入，待 CI 与设备验收 | PR #7；真实资料读取 / 编辑、获赞 / 关注 / 粉丝 / 互关统计、作品 / 私密 / 喜欢 / 收藏列表 |
| 商城目录 / 商品分类 / 购物车 | 首轮已接入，待 CI 与设备验收 | PR #8；商品目录、8 个分类、商品规格表、用户私有购物车、库存数量策略；Home「商城」入口已跳转目录页 |
| 订单查询 / 支付账本 / 退款记录结构 | 首轮数据库与订单查询页已接入，待 CI 与设备验收 | PR #8；客户订单列表、订单行快照、支付交易与退款记录表已建立；客户端只读，不允许客户端自行创建订单或写支付成功状态 |
| 运营后台 / 内容审核工作流 | 数据库已有部分基础表 | 管理端和完整工作流仍待开发 |

## 点赞、评论与收藏计数一致性（本轮）
- 首页信息流、Shorts 和统一作品详情页的点赞 / 评论操作后，优先重新读取 `posts.like_count` 与 `posts.comment_count`，使用数据库触发器维护的计数作为界面基准；读取失败时才回退到本地增量显示。
- 从作品详情返回首页卡片或 Shorts 后刷新计数，减少跨页面停留期间的旧数字。
- 作品详情页点赞、收藏及互动状态读取增加账号身份复核，避免账号切换期间把前一账号请求结果写入当前界面。
- 生产 Supabase 只读核验：`post_likes` 的 INSERT / DELETE 触发 `bump_post_like_count()`；`comments` 的 INSERT / DELETE 触发 `bump_comment_count()`；两个函数均按事件原子更新 `posts` 对应计数。匿名用户可读取公开作品及其评论；点赞、收藏的读写仅授予 authenticated，且写入校验 `auth.uid()` 与作品可见性。
- 本轮未修改生产数据库、RLS 或触发器。Flutter Analyze / Tests / 设备验收仍待执行。

## 个人主页列表刷新与权限复核（本轮）
- Profile 已有「作品 / 私密 / 喜欢 / 收藏」四类数据查询，分别读取作者作品、本人私密作品、本人点赞关联作品和本人收藏关联作品；媒体缩略图使用私有 `post-media` bucket 签名 URL。
- 修复列表刷新入口：个人主页支持下拉刷新，重新点选 Profile 主导航时同时刷新资料、社交统计和当前作品分类列表；刷新保留用户当前选择的分类。
- 账号隔离：Profile 主体按当前用户 ID 建立状态 key，切换账号后销毁旧资料与列表状态，再加载新账号数据。
- 生产 Supabase 只读核验：posts 的 anon SELECT 仅限 public；authenticated SELECT 包含公开、本人及关注者可见作品；post_likes 与 bookmarks 的 SELECT/写入受 authenticated 与本人 user_id 限制；post_media 对匿名仅开放 public 作品，对登录用户按本人 / public / 已关注作者可见性控制。未执行任何生产数据库写操作。
- Flutter Analyze / Tests / 设备验收尚未运行；以上为代码检查和生产策略只读核验结果。
- 最新候选提交 `b6508f8` 对应 GitHub Actions run #720 仍为 failure；`validate` job 的 `steps=null` 且日志 URL 不可用，iOS / Android jobs 均 skipped。该状态不能证明 Flutter 源码编译失败，也不能证明通过；需要恢复可执行 runner / workflow 日志后再验证。

## 当前开发分支

### PR #1：登录与认证基础

- 地址：https://github.com/Binn-Luo/likedo-app/pull/1
- 分支：`work/auth-and-safety-foundation`
- 最新认证 CI：Actions run `49104388183`，成功。
- 状态：PR 仍未合并；尚缺用户 Mac / Android 实机登录、邮箱回调和退出登录验收。

### PR #2：首页 Supabase 内容流

- 地址：https://github.com/Binn-Luo/likedo-app/pull/2
- 分支：`work/home-feed-foundation`
- 已新增 FeedPost 数据模型和 FeedRepository。
- 已接入公开 posts 与作者 profiles 联查。
- 对私有 `post-media` bucket 使用短时签名 URL；遵守现有匿名公开媒体读取策略，没有把 bucket 改为 public，也没有放宽数据库 RLS。
- 已加入分页、下拉刷新、加载 / 错误 / 空状态、关注频道登录提示、直播频道过滤。
- 附近和商城频道明确显示未接入提示，不伪装成已完成。
- 最新功能修正提交：`c37800b5448251a35370bd6629dcdb88f9a19999`。\n- 已明确区分“全部最新内容”和“个性化推荐”：推荐算法未接入前，不再把时间倒序内容伪装成推荐结果。\n- 最新验证运行：Actions run `49108402759`，Analyze 与 Test 已通过，Android Debug APK 正在构建。
- 状态：PR 仍未合并；设备实测尚未完成。

## Messages 私聊、群聊与互动通知（PR #5 + PR #6）

- 互动通知页从 Supabase `notifications` 读取当前用户通知，按时间倒序展示。
- 支持下拉刷新、单条标记已读、全部标记已读。
- 使用现有 `notifications` RLS：仅收件人可读取和更新自己的通知；未放宽权限。
- 支持 like、comment、comment_reply、follow 和系统通知的中英文文案。
- 新增通知模型、Repository 和模型映射测试。
- PR #6 分支 `work/direct-and-group-messaging` 基于通知分支，接入现有 `conversations`、`conversation_members`、`messages` 表。
- 会话列表按当前用户成员关系读取；支持按用户名创建或复用一对一私信。
- 新增群聊标题与创建者字段，使用 private schema 的 SECURITY DEFINER 函数在服务端原子创建群组与成员；public RPC wrapper 仅授予 authenticated 执行。
- 支持群聊创建、文本消息发送、消息历史读取、Supabase Realtime 新消息订阅、进入会话时安全标记对方消息已读。
- 消息读取与发送继续遵守现有成员 RLS；没有公开消息表或扩大会话读取权限。
- 新增 Flutter 会话列表、聊天线程和消息模型；通知功能保留。
- 尚待 CI、双账号实际互发、群聊多成员验收与设备验收。

## Create 发布基础（开发分支 work/create-publish-foundation）

- 已将 Create 页面从纯占位入口改为创作类型入口。
- 首轮支持文字动态、单图图文、短视频和长视频发布；作品集、直播、草稿箱仍明确显示开发中，未伪装成已接通。
- 发布前要求登录；游客关闭登录弹窗后仍可留在应用中浏览。
- 媒体上传到现有 private `post-media` bucket，路径按当前用户 ID 分区；不修改 bucket 公开性或 Storage RLS。
- 创建 `posts` 记录并写入 `post_media` 元数据，支持 public / followers / private 可见性。
- 上传或数据库写入失败时执行尽力回滚，清理已创建的帖子和媒体对象。
- 当前提交：`9767f1accf8d37dee2f98dde342c2897e3f87a77`；CI run `49122974105` 已排队，尚未验证通过。
- 尚缺多图图文、草稿持久化、作品集、直播、视频缩略图 / 转码、上传进度与断点续传、内容审核状态和设备验收。

## Supabase 已核验事实

- 已存在 `profiles`、`posts`、`post_likes`、`bookmarks`、`comments`、`follows`、消息、通知、媒体和内容审核相关表。
- `posts` 支持：video、short_video、live、image_text、text、collection、product。
- `posts` 与 `profiles` 已有外键关联；公开帖子允许 anon 读取。
- `post-media` bucket 当前为 private；Storage RLS 存在 `guest_read_public_post_media` 策略，通过 `private.can_read_post_media(name)` 限定公开帖子媒体。
- 不要为了方便客户端读取而将整个媒体 bucket 改为 public。
- 不要重建现有表或覆盖已有数据。
- Supabase Auth 的泄露密码保护仍有设置项待处理；未使用索引告警需逐项评估，不能批量删除。

## Shorts 播放器基础（PR #3 开发中）

- 分支：`work/shorts-player-foundation`，基于首页 PR #2。
- 新增公开短视频分页查询，仅读取 `visibility = public` 且 `content_type = short_video` 的内容。
- 使用现有私有 `post-media` bucket 短时签名 URL，不更改 Storage 可见性或 RLS。
- Shorts 页面替换静态占位：竖向 PageView、视频自动播放 / 循环、点击暂停与继续、作者和文案叠层、点赞 / 评论计数展示、加载 / 空 / 错误状态。
- 已接通真实互动：点赞 / 取消点赞写入 `post_likes`，收藏 / 取消收藏写入 `bookmarks`，评论列表读取 `comments`，发送评论写入 `comments`；游客触发这些写操作时调用现有可关闭登录弹窗。
- 初版 CI：Actions run `49110995762`，Analyze、Tests、Android Debug APK 均成功。\n- 后续修复：切换 Shorts 页面时，仅当前页播放，PageView 缓存的相邻视频保持暂停；提交 `f52243b3a94b70cd413c750cf31a6e318e3cb30b`，等待该提交的 CI。\n- 尚未实现主动预加载、观看记录、推荐排序、广告和播放器性能调优；需继续开发并设备验收。

## 下一步执行顺序

1. 通过 PR #2 的 Analyze、Test、Android Debug APK 检查；修复实际发现的问题。
2. 完成首页公开混合内容流的设备验收与频道行为，补充搜索入口和真实媒体体验。
3. 完成 Shorts 播放器的预加载、观看记录、互动写入与性能优化，并进行设备验收。
4. 完成 Create：媒体选择、上传、草稿、发布、失败重试。
5. 完成互动闭环：点赞、评论、关注、收藏、通知。
6. 完成 Messages 与 Profile。
7. 按第一阶段范围完成商城、订单、支付、退款、售后及创作者橱窗。
8. 持续完善未成年人保护、内容审核、隐私、安全、国际合规和运营工具。

## 验收规则

- 代码已提交不等于功能已完成。
- CI 通过不等于设备体验已通过。
- 数据库有表不等于业务流程已接通。
- 对用户可见的功能必须有真实行为，不能只做静态按钮。
- 每个模块完成后进行竞品对标，并将可借鉴点转化为 LikeDo 的具体体验改进。
- 未经明确同意，不执行删除数据、清空目录、覆盖用户文件等不可逆操作。


## PR #6：私聊与群聊基础

- 分支：`work/direct-and-group-messaging`，基于 PR #5。
- Supabase migration：`add_secure_group_messaging_and_read_receipts` 已应用并核验字段、函数权限。
- Flutter 已接入会话列表、按用户名发起私信、创建群聊、消息发送 / 历史、Realtime 新消息和进入会话时的已读标记。
- 当前仍是文字消息首版；图片、视频、语音、消息撤回、屏蔽 / 举报、群管理员、邀请链接、消息搜索、推送通知和端到端加密仍需后续开发。
- PR 与 CI 待建立 / 验证；不能将代码提交或 CI 成功视为真实双账号验收。


## PR #7：个人主页基础数据闭环

- 分支：`work/profile-foundation`，基于消息私信 / 群聊 PR #6。
- 新增 ProfileRepository：读取和编辑当前用户资料，调用既有社交统计 RPC，并计算互关数量。
- Profile 页面接入真实昵称、用户名、头像 URL、简介和社交统计。
- 作品 / 私密 / 喜欢 / 收藏四个 Tab 接入 Supabase 查询；访客仍可浏览个人页入口，账号数据要求登录。
- 八个快捷入口保留产品既定顺序；设置 / 全部功能进入设置页，其余订单、钱包、历史、下载、客服、隐私入口仍待各自业务模块接通。
- 当前只实现资料与内容列表首轮；头像上传、个人主页公开访问 / 关注关系操作、作品详情与媒体网格、订单 / 钱包等仍需后续开发。
- PR 与 CI 待验证；设备验收尚未完成。


## PR #8：商城目录与购物车基础

- 分支：`work/commerce-catalog-cart`，基于 Profile PR #7。
- Supabase migration：`commerce_catalog_cart_foundation` 已应用，新增 `product_categories`、`products`、`product_variants`、`cart_items`；8 个双语商品分类已写入。
- 所有新表均启用 RLS。游客只能读取启用分类、在售商品和有效规格；游客不能读取购物车。购物车仅允许登录用户读取和修改自己的行。
- 卖家只能管理自己的商品与规格；买家只能将有效商品 / 规格加入自己的购物车。
- 后续 migration `commerce_cart_guest_privilege_hardening` 已撤销 anon 对购物车表的全部权限；`commerce_cart_stock_guard` 增加购物车数量不得超过对应商品 / 规格库存的策略校验。
- Flutter 已接入首页商城频道跳转、商品分类筛选、在售商品目录、加入购物车、购物车数量调整和按币种分别显示小计。
- 购物车结算按钮目前只展示真实支付接入前的说明，不会模拟扣款；订单创建、税费、物流、支付网关、支付回调验签、幂等、退款和售后仍待开发。
- PR：https://github.com/Binn-Luo/likedo-app/pull/8
- 当前 CI：Actions run `49131414459`，排队 / 等待运行；尚未通过。
- 设备验收尚未完成。


### 商城订单与支付基础补充（PR #8）

- 已建立 `orders`、`order_items`、`payment_transactions`、`refund_records` 四张订单 / 支付账本表。
- 订单行保存商品名称、规格、SKU、数量和成交单价快照，避免商品后续改名 / 调价影响历史订单。
- 所有订单、支付、退款表均启用 RLS；anon 无权读取，客户端无权插入或更新订单与支付状态。
- 订单创建、支付状态变更、退款结果必须由服务端受信任流程执行；客户端不能自行伪造支付成功。
- 已接通 Profile「订单」快捷入口和订单列表读取界面。
- 真实支付网关尚未接入，因此当前购物车不执行扣款、不生成虚假订单。还需确定可服务全球市场的支付服务商及商户账户，然后接入服务端支付意图、Webhook 验签、幂等、税费、物流、退款与售后。
- Supabase Security / Performance 检查：本轮新建表均启用 RLS；已修复商城产品 / 规格表的重复宽松 SELECT policy 告警。当前仍有一项既有 Auth 设置告警：Leaked Password Protection Disabled，未擅自更改账户安全设置。


### 商城目录体验扩展（PR #8）

- 商品卡片可进入独立商品详情页，展示商品图片、标题、价格、库存和介绍。
- 商品搜索已接入 Supabase 商品标题模糊匹配，搜索结果可直接进入详情页。
- 商城顶部新增搜索入口；购物车入口保留。
- 最新变更已推送 GitHub。CI 的 Analyze 和 Tests 步骤已通过；此前 Android APK Build 步骤仍在运行，后续快速连续提交导致较早的 Actions run 被取消，最终分支版本仍需等待一次完整 CI。


### 收货地址管理（PR #8）

- Supabase 新增 `customer_addresses`，保存收件人、电话、国家 / 地区代码、省州、城市、区县、地址行、邮编和配送备注。
- 地址表启用 RLS；anon 无权读取；登录用户仅能增删改查自己的地址。
- 新增 `set_default_customer_address`，使用 SECURITY INVOKER，显式校验登录身份与地址归属，并在数据库事务中切换默认地址；执行权限仅授予 authenticated。
- Flutter 新增收货地址列表、新增、编辑、删除、默认地址设置；购物车增加地址入口。
- 国家 / 地区代码校验为两位字符；首次添加地址自动设为默认，后续新增地址不会覆盖用户已选默认地址。
- 已添加地址模型单元测试。
- 数据库权限检查通过：RLS=true，anon SELECT=false，authenticated 的 SELECT/INSERT/UPDATE/DELETE=true。
- 最新 Flutter CI run `49132943813` 尚处于 pending，待运行后核对 Analyze / Tests / Android build。


### 商家商品管理基础（PR #8）

- 新增商家商品管理页，从商城顶部商家中心入口进入。
- 登录商家可查看自己的商品、创建商品草稿、编辑商品名称 / 描述 / 价格 / 币种 / 库存 / 分类 / 封面 URL。
- 商品可从草稿上架、从销售中下架归档、从归档恢复草稿。
- 写入始终绑定当前 Supabase Auth 用户，继续由 products 表现有 RLS 验证 seller_id 所有权。
- 已新增 SellerProduct 模型单元测试。
- 当前图片输入为封面 URL，尚未接入商品图片上传、SKU 规格编辑和商家订单履约页面。


### 本轮补充验收记录
- 收货地址表权限已现场查询：RLS 开启；anon SELECT=false；authenticated SELECT / INSERT / UPDATE / DELETE=true。
- 默认地址 RPC 的 `prosecdef=false`，即 SECURITY INVOKER；仅授予 authenticated 执行。
- 商家商品管理基于既有 products RLS：SELECT 仅销售中目录或本人商品；INSERT / UPDATE 校验 seller_id 属于当前 auth.uid()。
- 当前仍未完成真实支付服务商配置、税务 / 运费报价和设备端验收；不生成虚假扣款记录。


### 商品图片上传（PR #8）

- Supabase Storage 新建公开读取的 `product-media` bucket，单张限制 10 MiB，仅允许 JPEG / PNG / WebP。
- 上传、更新和删除策略要求对象路径第一段为当前登录用户 UID，商家不能覆盖或删除其他账号的图片。
- Flutter 商家商品编辑器可从相册多选图片；上传到 `{user_id}/{product_id}/{uuid}.{extension}`，成功后写入 products.image_urls，并在没有封面时自动使用第一张上传图片。
- 上传使用随机对象名，避免覆盖其他文件；批量上传失败时尝试清理本批次已上传对象。
- iOS 增加照片图库用途说明；image_picker 依赖原本已存在，不新增包。
- Storage bucket 与三条所有权策略已查询确认存在。尚未进行真实 iOS 设备相册与网络上传验收。
- Supabase Flutter 依赖继续锁定 v2 兼容线；2026-11 发布的 v3 是重大版本升级，当前未贸然升级。


### 买家端商品图集（PR #8）

- 商城商品详情和购物车商品查询读取 `image_urls`。
- 商品详情页支持左右滑动浏览封面与多张商品图，并显示页码圆点。
- 新增买家端图集字段解析测试。


### SKU 商品规格管理（PR #8）

- 新增商家商品规格管理页，支持规格新增、编辑、删除与启用 / 停用。
- 每个规格支持名称、SKU 编码、可选独立价格和独立库存；价格留空时继承商品价格。
- 规格数据操作限定在对应 product_id，数据库既有 RLS 再校验商品 seller_id 所有权。
- 新增规格模型字段单元测试。


## PR #9：订单创建、库存预留与卖家履约

- 分支：`work/checkout-order-reservations`，基于商城 PR #8。
- 新增数据库字段：收货地址快照、库存预留到期时间、库存释放时间、价格报价状态和取消原因；订单行保存 variant_id。
- 新增 `order_shipments`，卖家与买家仅能读取与自己有关的物流记录；服务端角色拥有订单履约所需的最小读写权限。
- 新增服务端原子订单创建函数：按币种拆单、校验地址归属、锁定购物车 / 库存行、校验商品和 SKU 状态、保存商品 / 规格 / SKU / 单价快照、扣减可售库存、清空已结算购物车。
- 订单创建使用 UUID 幂等键，重复请求返回原订单，不重复扣库存。
- 未付款订单预留库存 20 分钟；pg_cron 每分钟运行过期释放函数，恢复商品 / SKU 库存并取消超时订单。
- 新增受 JWT 保护的 Edge Functions：`checkout-create-order`、`checkout-cancel-order`、`seller-orders`；三个函数均已部署为 ACTIVE。
- Flutter 已接入结算地址选择、订单创建结果、我的订单取消、卖家订单列表、备货状态、填写承运商 / 运单号发货、买家查看物流。
- 买家端商品详情已增加 SKU 规格选择；购物车按所选规格显示名称、SKU、价格和库存。
- 修复 cart_items 的 SKU RLS 关联校验，确保 variant_id 必须属于当前 product_id；新增购物车 / 订单行外键索引。
- 数据库已验证：服务端角色具备订单 / 物流必需权限；匿名与 authenticated 不能直接执行受信任订单函数；购物车 SKU 写入策略使用正确的 product_id 关联；过期库存 cron 任务处于 active。
- 当前订单金额状态为 `estimate_only`，只计算商品金额；税费、最终运费、折扣报价和实际支付尚未开放，不会扣款。支付服务商与商户账户待确定。
- Supabase 性能 Advisor 目前剩余未索引外键仅涉及既有 conversations 与 refund_records；本轮新建商城外键索引已补齐。
- Flutter CI 与真机验收仍待最终结果；本 PR 未合并。


### PR #9 补充安全与金额校验

- 订单创建在事务中按固定顺序锁定商品与 SKU 行，并从锁定后的数据库记录读取卖家、名称、价格、库存和币种，避免并发改价导致订单快照不一致。
- 使用事务级 advisory lock 串行化相同用户的相同幂等键请求；库存扣减、订单行写入和购物车清理处于同一数据库事务。
- 金额保持数据库原始 numeric 精度，不把全球所有币种强制四舍五入为两位小数；实际支付报价层再按币种最小单位处理。
- 商品币种在结算过程中若发生变化，服务端拒绝本次订单并要求重新结算。
- 删除 SKU 时级联删除该 SKU 对应购物车行，避免原规格被删除后购物车静默变成购买商品默认规格。
- 现场查询确认数据库尚无订单记录，未创建测试订单或模拟支付数据；库存预留 cron 最近多次执行均为 succeeded。


## PR #10：商城退款申请基础（开发中）

- 分支：`work/payment-refund-foundation`，基于 PR #9。PR #10 负责退款申请与账本安全基础；售后申请与商家审核已拆分到后续 PR #12。
- 新增 `order_return_requests`，保存订单行、买家、商家、数量、申请金额、币种、原因、买卖双方处理状态和审核记录时间。
- 数据库启用 RLS；买家只能读取自己的申请，商家只能读取分配给自己的申请；客户端没有直接 INSERT / UPDATE 权限，申请创建和审核均通过 JWT 验证的 Edge Function 执行。
- 新增 `order-after-sales` Edge Function，已部署为 ACTIVE；支持买家查看 / 创建售后申请，商家查看并同意 / 拒绝申请；申请金额由服务端从订单行单价和数量计算，不接受客户端传入金额。
- 同一订单商品行限制一个未结束申请，避免重复申请；重复请求由唯一索引兜底。
- Flutter 新增买家售后申请入口、数量 / 原因 / 说明填写、申请记录页；商家订单页新增售后处理入口和审核页面。
- 同意申请不代表已退款；退货物流、平台仲裁、实际支付渠道退款、退款 Webhook 与售后时限规则仍未完成，不会伪造退款成功。
- 本 PR 尚待 CI、数据库权限复核、端到端测试与设备验收。

- 金额精度补强：售后申请金额改由 PostgreSQL numeric 在事务中按订单行单价 × 申请数量计算；Edge Function 不再使用 JavaScript Number 计算金额。创建函数为 SECURITY INVOKER，执行权限仅授予 service_role，已现场验证 anon / authenticated 无 EXECUTE 权限。


## PR #12：商城售后申请与商家审核（开发中）

- 分支：`work/commerce-after-sales-stacked`，基于 PR #10 的退款基础分支；PR #11 为早期重复分支，已关闭，不作为交付分支。
- 新增买家售后申请记录、商家审核页面和 `order-after-sales` Edge Function；数据库以 RLS、服务端身份校验、唯一未结束申请索引和 PostgreSQL numeric 金额计算保护流程。
- Supabase Edge Function 已部署 ACTIVE，JWT 验证开启；数据库权限已现场核验，anon / authenticated 无权直接写入售后申请或执行创建 RPC。
- 修复 Edge Function Authorization Bearer 解析正则，避免登录请求头无法正确提取 token；修复提交：`fc4ffdf079d066f0227ea83cfe2c391f9d24830b`。
- CI：原 PR #12 工作流曾排队；上述修复提交已触发新的 push 工作流 run `49185674250`，等待执行。此前 Flutter 分析和测试步骤在 PR #10 / PR #9 的相应版本上通过，但 PR #12 最新分支仍须以本次完整 CI 为准。
- 尚未完成真实支付退款、退货物流、平台仲裁、退款 Webhook 与真机双账号端到端验收；商家同意售后申请不等于退款成功。


## PR #13：售后累计数量防超额（开发中）

- 分支：`work/after-sales-quantity-guard`，基于 PR #12。
- 修正同一订单商品行在前一次申请被拒绝 / 取消后再次申请时，累计售后数量可能超过原始购买数量的漏洞。
- PostgreSQL 在锁定订单行后汇总此前未被拒绝 / 取消的申请数量，再校验本次数量；并发申请按订单行锁串行化。
- Edge Function 将新错误码映射为 422；买家端给出明确的数量超限提示。
- 本次仅提交代码和迁移文件到 GitHub 分支；尚未将迁移应用到 Supabase 生产项目，也未改变现有数据。
- 待 CI、迁移审查、权限核验及设备端双账号验收。


## PR #14：支付渠道事件账本与服务端结算保护（开发中）

- 分支：`work/payment-event-ledger`，基于 PR #13。
- 新增 provider-neutral 的 `payment_provider_events` 事件账本：保存支付渠道、事件 ID、支付 ID、金额、币种、事件类型和原始载荷 SHA-256，不保存银行卡数据或完整 Webhook 原文。
- 对 `(provider, provider_event_id)` 建立唯一约束，对 `(provider, provider_payment_id)` 建立唯一索引，防止重复事件和支付 ID 映射冲突。
- 新增 `apply_verified_payment_provider_event` 服务端 RPC：仅 service_role 可执行，供未来已完成签名验真的渠道 Edge Function 调用；校验金额与币种、幂等处理重复事件、防止失败 / 取消事件覆盖已成功支付。
- 支付成功时，仅当订单最终报价已完成、库存预留仍有效且金额 / 币种完全匹配，才将订单置为 paid；逾期、库存已释放或报价不匹配的成功扣款将进入 disputed，供人工对账，避免“钱已收但订单却正常发货”。
- 本 PR 只建立数据库层支付事件处理基础；没有接入具体支付商、没有创建支付意图、没有真实扣款，也没有应用生产迁移。
- 待 SQL 迁移审查、CI / 数据库分支验证、支付商选择及后续签名验真 Edge Function。


## PR #15：支付意图基础（开发中）

- 分支：`work/payment-intent-foundation`，基于 PR #14。
- 新增服务端管理的 `payment_intents`，并通过 JWT 验证的 Edge Function 创建 / 复用买家订单支付意图。
- 金额、币种来自已锁定且已完成最终报价的订单；要求库存预留仍有效；幂等键按买家隔离。
- 当前没有配置支付商，接口明确返回 `payment_ready=false`；不代表授权、扣款或支付成功。
- CI run `49237924123`：Analyze、Tests、Android Debug APK 均成功。
- 未应用生产迁移，未部署支付扣款能力。

## PR #16：服务端税费与运费报价（开发中）

- 分支：`work/order-pricing-engine`，基于 PR #15。
- 新增币种最小单位元数据、受信任商品税务分类、按地区生效的税率与卖家运费规则、报价快照。
- 服务端锁定订单并按币种、卖家、税务分类计算报价；缺少必要配置时失败关闭，不猜测税率或运费。
- 未配置汇率、税务或运费默认值；没有接入税务服务商、承运商 API 或折扣引擎。
- Actions run `49239396084`：Analyze 与 Tests 已成功；Android Debug APK 当时仍在构建，待最终状态核对。
- 未应用生产迁移。

## PR #17：结算页接入最终报价（开发中）

- 分支：`work/checkout-pricing-ui`，基于 PR #16。
- 结算创建订单后逐单调用服务端最终报价；报价成功展示确认金额，配置缺失时显示具体错误。
- 仍明确提示支付渠道未配置，不会模拟扣款。
- Actions run `49239539091`：Analyze 与 Tests 已成功；Android Debug APK 当时仍在构建，待最终状态核对。
- 未应用生产迁移，未完成设备验收。

## PR #18：支付意图与支付交易账本关联（开发中）

- 分支：`work/payment-intent-ledger-link`，基于 PR #17。
- 新增唯一的 `payment_intents.payment_transaction_id` 外键，关联现有 `payment_transactions` 账本记录。
- 新增仅 service_role 可执行的 `link_payment_transaction_to_intent`：逐项校验订单、买家、金额、币种和支付渠道，避免错单或跨用户关联。
- 新增数据库触发器：支付交易账本状态变化时，同步更新关联支付意图；退款状态保留为 `partially_refunded` / `refunded`，不混同为普通支付成功。
- 本 PR 只补齐数据关联和状态同步，不创建支付商订单、不执行真实扣款，也不部署生产迁移。
- 待 SQL 审查、数据库分支验证、CI 和支付商适配。


## PR #18 后续：全球币种金额显示统一（开发中）

- 新增统一金额格式化工具，使用 Intl / CLDR 对 ISO 4217 币种应用对应小数位数，不再将所有币种强制保留两位。
- 已覆盖商城列表、商品详情与规格、搜索结果、购物车、结算确认、买家订单、退款金额、卖家商品与 SKU 管理。
- 订单金额标签修正为“订单总额 / Order total”，此前界面把 `grand_total` 标成商品小计，容易误导。
- 增加 USD（2 位）、JPY（0 位）、KWD（3 位）及异常币种代码的格式化测试。
- 此次仅修改客户端显示与测试，不修改价格计算、汇率、税率或支付逻辑。
- 待 CI 验证和代码审查。


## 2026-12-16：整合候选分支审查记录

### 本轮已核验

- PR #24 仍为 Draft / Open，目标分支为 `main`；整合分支为 `integration/likedo-release-candidate-20261215`。本轮读取时包含 268 个提交、75 个变更文件；未合并。
- GitHub Actions 最近一次 Runner 尝试在 job steps 尚未生成时失败，不能据此判断 Flutter Analyze、Tests 或 Android / iOS 构建失败。开发继续采用代码审查、数据库只读审计和可用的本地 / 替代执行环境；Runner 恢复后补齐正式 CI 证据。
- Supabase 项目状态为 ACTIVE_HEALTHY。生产环境当前列出的 5 个 ACTIVE Edge Functions 为 checkout-create-order、checkout-cancel-order、seller-orders、customer-request-refund、order-after-sales，均开启 JWT 验证。
- 生产环境迁移记录当前止于 `20261216052412 index_conversations_created_by`。整合分支新增的支付事件账本、支付意图、订单定价和支付交易关联迁移（`20261214020100` 至 `20261214020400`）尚未出现在生产迁移记录中。
- 整合分支包含 `airwallex-webhook`、`payment-intent-create`、`order-finalize-pricing` 等支付相关 Edge Function 源码；这些函数尚未出现在生产 ACTIVE 函数清单中。当前不得把分支源码视为已部署能力。
- 当前结算客户端会调用 `order-finalize-pricing`，但该函数尚未部署到生产环境；因此生产端最终报价流程尚未完成联调。
- `payment-intent-create` 源码明确返回 `payment_ready=false` 和 `PAYMENT_PROVIDER_NOT_CONFIGURED`；Airwallex Webhook 源码存在签名验证与事件账本处理逻辑，但仅有源码不代表支付商账户、密钥、回调配置和生产部署均已完成。真实扣款、支付成功、退款成功仍未验收。
- 首页“附近”频道当前尚未接入真实地理位置 / 附近内容查询；代码对该频道不执行普通 Feed 查询。不可标记为已完成。
- 首页“推荐”当前使用公开内容的点赞数、评论数及发布时间进行确定性排序，不是个性化推荐系统。
- Supabase 安全检查仍报告 Auth 泄露密码保护未启用；该设置需在 Supabase Auth 配置中处理，不能通过现有数据库迁移假装修复。

### 发布前阻断项

1. 审查并验证 PR #24 中新增的数据库迁移，再按顺序部署 Edge Functions；不得先部署后审查，也不得把未应用迁移的函数单独投入生产。
2. 完成支付服务商商户账户、环境密钥、Webhook 回调配置、签名验证、幂等、金额 / 币种一致性和失败 / 重试 / 退款测试；在此之前商城只能作为目录、购物车和订单基础，不得开放真实收款。
3. 完成游客浏览、登录 / 注册 / 邮箱验证 / 退出、发布互动、消息权限和媒体访问的端到端测试。
4. 完成 Android / iOS 设备验收；CI 恢复后补充 Analyze、单元测试、构建及模拟器运行证据。
5. 启用并验证泄露密码保护；继续审查未成年人保护、举报审核和全球地区合规规则。

### 操作边界

- 本轮只读检查 GitHub 分支源码和 Supabase 生产元数据；没有应用生产数据库迁移、部署 Edge Function、创建测试订单或触发真实支付。
- PR #24 保持 Draft，未合并到 main。


### 2026-12-16 追加：Profile 退出登录

- 复核整合分支 `ProfileScreen` 后发现虽已有 `AuthService.signOut()`，但个人页没有可见的退出登录入口。
- 已在个人页“我的作品”区域之后增加登录态专属“退出登录”操作，包含二次确认、调用 Supabase Auth signOut 和失败提示。
- 提交：`d0c62da99db690262d597d4d06ae569bd4658beb`。
- 尚待 Flutter Analyze / widget test 与实际登录态设备验证；当前不宣称该改动已通过 CI。

### 2026-12-16 追加：生产权限与支付迁移静态审查

- 复核 Supabase Security Advisor 的 `moderation_review_queue` 无策略提示：该表确实启用 RLS 且无 policy，但当前表级权限仅授予 `postgres` 与 `service_role`，未授予 `anon` / `authenticated`。因此它是后台服务专用队列，不应为消除 Advisor 提示而开放客户端策略；保留现状并记录为预期的 service-only 设计。
- 复核 `profiles`：匿名读取权限仅覆盖 id、username、display_name、avatar_url、bio、created_at、updated_at；表中没有 email、手机号等字段。匿名读取策略当前为全行可读，适用于公开资料展示；未来若增加隐私字段，应改为公开资料视图或列级授权，不要直接扩展匿名 SELECT。
- 复核生产 public SECURITY DEFINER 函数的 ACL：订单创建 / 取消、退款申请、过期库存释放等敏感 RPC 的执行权限限制为 service_role（触发器函数仅 postgres）；未发现这些敏感 RPC 对 anon / authenticated 开放。相关函数仍需结合函数体和调用 Edge Function 持续审查。
- 静态审查候选分支支付迁移：支付事件账本、支付意图及其关联表均启用 RLS，并撤销 public / anon / authenticated 表权限，仅授予 service_role；关键 RPC 显式撤销客户端 EXECUTE 权限。支付事件处理校验支付金额 / 币种与账本一致，并按 provider + event ID 幂等。
- 定价引擎按订单地址、币种、卖家、税务分类匹配生效中的运费和税率；缺少配置时失败关闭，不填入臆测税费或运费。当前迁移尚未应用到生产，以上为源码审查结论，不是生产联调验收。
- 发现支付接入仍处于基础设施阶段：`payment-intent-create` 只建立内部支付意图并返回 `payment_ready=false`；Webhook 与支付相关函数尚未部署生产，且真实支付服务商配置、密钥、商户开户与回调联调未完成。商城不能标记为已具备真实收款能力。
- Security Advisor 的 `moderation_review_queue` 项属于无客户端策略的后台专用表提示；`auth_leaked_password_protection` 仍是实际待处理的 Auth 安全设置。未擅自修改生产 Auth 配置。
- 本轮为只读生产权限检查与候选迁移源码审查；没有执行 DDL、部署函数、创建订单或触发支付。PR #24 继续保持 Draft / Open，未合并。

### 2026-12-16 追加：生产商城 Edge Function 逐项复核
- 生产 `checkout-create-order`：要求 Bearer token 并通过 Supabase Auth `getUser` 验证真实用户；RPC 参数中的 customer_id 来自已验证用户，不接受客户端指定买家身份；服务端创建订单并明确返回 `pricing_status=estimate_only`。
- 生产 `checkout-cancel-order`：同样先验证 JWT，再以当前用户 ID 调用取消 RPC；数据库函数按订单 customer_id 锁定订单，并只允许取消尚未付款且库存预留未释放的订单。
- 生产 `customer-request-refund`：JWT 验证后以当前用户 ID 调用退款申请 RPC；数据库再次校验订单、支付交易归属、支付已验证状态、币种及剩余可退款金额，并以幂等键防止重复申请。该接口只创建 `requested` 退款记录，Edge Function 明确返回 `provider_refund_started=false`，不代表已向支付渠道发起退款。
- 生产 `order-after-sales`：客户列表按 customer_id 限定，商家列表 / 审核按 seller_id 限定；商家审核更新附带 seller_id 与 submitted 状态条件，避免越权审核或重复审核。该流程仍不等于真实退款。
- 生产 `seller-orders`：以已验证用户作为 seller_id；订单操作前先验证该订单存在属于该卖家的订单行；仅 paid / processing 订单允许进入备货 / 发货流程。
- 以上为读取生产函数源码后的静态复核；未执行真实订单、退款或发货操作。当前真实支付、退款渠道能力仍未上线。

### 2026-12-16 追加：登录、游客访问与内容权限复核

- 登录 / 注册由可关闭的独立 `AuthDialog` 提供；关闭弹窗返回 false，不阻断游客浏览。注册无即时 session 时提示用户完成邮箱验证；密码登录对未验证邮箱提供明确提示。
- Flutter 使用 Supabase PKCE 流程；Android Manifest 与 iOS Info.plist 均注册 `com.example.likedo://login-callback` scheme。Supabase Dashboard 的 Redirect URL allow-list 和真实邮箱投递 / 回跳仍需运行环境验证，源码配置本身不能证明线上邮件链路已验收。
- 生产 RLS：游客可读取 public posts、public post comments 与关联媒体；followers/private 内容按作者、关注关系及当前用户隔离；likes、follows、comments 写入均要求 authenticated 并校验操作人身份。
- 私信 / 会话 / 通知表启用 RLS；会话与消息读取依赖成员校验，发送消息要求 sender_id 等于 auth.uid() 且为会话成员；通知读取和更新限定 recipient_id 为当前用户。
- `post-media` bucket 当前为 private，匿名读取通过 `private.can_read_post_media` 判断关联作品是否公开；关注者内容按 follow 关系判定。上传对象路径要求以当前用户 ID 开头。bucket 目前未配置文件大小上限及 MIME allow-list，需在上线前补充服务端存储约束与媒体审核流程。
- 发现登录弹窗的 `reason` 参数此前未使用，发布、关注、点赞、评论、收藏、消息和个人主页等入口无法解释登录原因。已在候选分支实现中英文原因提示，并覆盖现有 reason 值（publish/create、view_following_feed、messages、follow、like、comment、bookmark/save、profile）。
- 新增 `test/shared/widgets/auth_dialog_test.dart`，覆盖发布操作的登录原因展示、关闭按钮和关闭后返回 false。当前 GitHub Runner 尚未正常分配，本次新增测试尚未执行，不能标记为测试通过。
- 本轮只修改候选分支客户端登录提示与测试文件，并更新开发记录；未修改生产数据库、Auth 设置或 Storage bucket 配置，未合并 PR。

### 2026-12-16 追加：互动计数与通知触发器复核

- 生产数据库存在评论、点赞计数触发器：评论新增 / 删除同步调整 posts.comment_count；点赞新增 / 取消同步调整 posts.like_count，删除时使用 greatest(0, count - 1) 防止负数。
- 评论通知发送给作品作者；回复评论时也通知父评论作者，并避免作者本人给自己发通知、避免重复通知作品作者。
- 点赞通知仅在点赞者不是作品作者时发给作者；关注通知仅在 follower_id 与 following_id 不相同时发送。
- 新消息触发会话 updated_at 更新，支撑消息列表排序。
- 以上为生产数据库触发器源码静态复核，未执行真实点赞、评论、关注或私信操作。


## 2026-12-16：密码找回与恢复回跳（候选分支）

- 登录弹窗新增「忘记密码？」入口；仅要求有效邮箱，不要求用户先填写密码。
- 通过 Supabase Auth `resetPasswordForEmail` 发送重置邮件，回跳地址复用已配置的 `com.example.likedo://login-callback` PKCE 回调。
- AuthService 监听 `AuthChangeEvent.passwordRecovery`，维护独立的密码恢复状态；GoRouter 仅在收到恢复事件后进入 `/reset-password`，不会把普通登录或游客浏览重定向到登录页。
- 新增双语重设密码页面，校验新密码长度和二次确认，通过 Supabase `updateUser(UserAttributes(password: ...))` 更新密码。
- 新增密码重设表单 Widget Test，并扩展登录弹窗测试检查忘记密码入口。
- 本次变更仅提交到 `integration/likedo-release-candidate-20261215`，PR #24 仍为 Draft，未合并 main。
- **未验证事项**：GitHub Actions Runner 当前存在分配前失败，尚未运行本轮 Flutter Analyze / Tests / Android APK；Supabase Auth Redirect URL 白名单、邮件模板实际跳转、Android/iOS 真机回跳和真实邮箱重置仍需设备验收。代码接入不等于邮件链路已完成。


### 2026-12-16：本轮 CI 与发布上传审查补充

- 密码找回代码提交后触发 Actions run `49735367542`（PR #24，head `9d35ba552424baff9df353380b612d6b48e56c31`）；Job 在 Runner 分配前失败，GitHub 返回无执行 steps，故本轮 Analyze、Widget Tests、Android / iOS 构建均没有实际运行。不能将其归类为 Flutter 代码测试失败，也不能视为通过。
- Create 上传链路审查：当前客户端先上传 `post-media`，再写入 `posts` 与 `post_media` 元数据；失败时有尽力回滚逻辑。客户端 MIME 类型目前可从文件声明或扩展名推断，未知扩展名存在默认回退；上传前没有文件大小限制。
- 生产 `post-media` bucket 当前未配置 `file_size_limit` 与 `allowed_mime_types`。由于同一 bucket 同时存图片和视频，不能在未明确图片 / 视频容量策略及格式范围前随意设置统一限制。后续需设计分桶或服务端校验，再以迁移方式实施；本轮未改动生产 Storage。


### 2026-12-16：Create 媒体上传输入校验

- 新增 `MediaUploadPolicy`，依据扩展名与声明 MIME 一致性检查图片 / 视频类型；拒绝未知扩展名、图片 / 视频类型不匹配及声明类型冲突，不再把未知文件静默标成 JPEG / MP4。
- 上传前检查文件可读取且非空；元数据中的 MIME 与文件大小复用同一轮校验结果。
- 新增纯单元测试覆盖支持类型、通用 MIME 声明、未知格式和类型冲突。
- 这属于客户端输入校验，不是安全边界；生产 Storage bucket 仍缺服务端文件大小 / MIME 限制，不能据此宣称上传安全策略已经闭环。未改动生产 Storage。


### 2026-12-16：媒体上传限制与生产 Storage 复核

- 客户端新增 45 MiB 上传上限，低于 Supabase 文档所述 Free 项目 50 MB 全局上限，避免客户端先上传后才收到全局大小拒绝；该值只是客户端预检。
- 生产数据库只读核实：`post-media` 是私有 bucket，`file_size_limit` 与 `allowed_mime_types` 均为 NULL；现有 Storage RLS 的上传策略要求对象路径第一段等于当前 `auth.uid()`，访客只有公开媒体读取策略。
- 当前 `post_media` 表有 2 条媒体记录，均为 `image` 类型，但 `mime_type` 与 `file_size_bytes` 均为空；没有其他 bucket 的记录。此次只读检查没有修改记录或对象。
- Feed 目前通过固定 bucket `post-media` 生成签名 URL，因此不能只把媒体拆分到多个 bucket 而不同时改造 Feed、Shorts 和媒体元数据解析。下一步服务端限额应优先在现有私有 bucket 上落地，再评估分桶。
- Supabase 官方文档明确支持 bucket 级 `fileSizeLimit` 与 `allowedMimeTypes`，并说明 bucket 限制不能高于项目全局限制；生产配置尚未更改。需要通过经过审查的迁移/部署流程实施，并在实施前确认项目全局限额。


### 本轮交付核对

- 媒体上传客户端限制现为 45 MiB；新增测试断言该限制。重设密码成功提示已改为准确表述，不再暗示用户必须重新登录。
- 最新代码提交为 `e318492c863f90bcce0b39c25d0cb35823673a12`；随后进度文档提交为 `69db8be6ecca48a9f252ca550bd3d311f52d69c6`。
- PR #24 当前仍 open / Draft，GitHub 当前报告 mergeable=true；仍未合并。
- 对应代码 CI run `49736101630` 的 validate job 失败且 steps=null，iOS 与 Android jobs skipped。未获得编译器输出，因此不能判断是否存在 Dart 编译错误，也不能报告测试通过。



### 2026-12-16：密码恢复冷启动事件订阅修正与 Storage 复核

- 复核 Supabase Flutter SDK 当前深链接实现：SDK 在 `Supabase.initialize()` 完成后异步处理启动时收到的 Auth 回调；应用应在初始化 Future 完成后立即订阅 `onAuthStateChange`。原实现直到 Flutter 首帧构建 GoRouter 时才惰性创建 AuthService，存在错过冷启动 `passwordRecovery` 事件的时序窗口。
- 已在候选分支 `lib/main.dart` 中，于 `Supabase.initialize()` 完成后、`runApp()` 之前主动访问 `AuthService.instance`，确保恢复事件监听器提前注册。提交：`4302ccd7e984382074d6c7b388e320a64a2a884e`。该修复缩小并针对性解决订阅时序问题，但仍需 Android / iOS 冷启动邮件链接实机验证。
- 生产 Storage 只读复查：`post-media` 当前仅有 2 个对象，Storage 元数据 MIME 均为 `image/png`，合计 118,272 bytes；`post_media` 表对应 2 行均为 image，但数据库 MIME / 文件大小字段为空。未发现现有视频对象，因此未来可在完整验证兼容性后对当前 bucket 设置服务器端允许类型；但还需确认 HEIC 与视频容器在客户端解码 / 播放链路中的实际支持，不能仅依据扩展名开放。
- 生产 bucket 配置再次确认：`post-media` 为 private，文件大小限制与 MIME allow-list 均未设置；`product-media` 已设置 10 MiB 与 JPEG / PNG / WebP allow-list。当前没有可用的 Supabase Storage bucket 更新工具，因此没有直接改生产配置，也没有绕过迁移 / 部署审查。
- Security Advisor 最新检查仍提示 Auth 泄露密码保护未开启；`moderation_review_queue` 无 RLS policy 的提示仍保留，该表此前已确认无 anon / authenticated 表权限，是服务端专用队列，不应为了消除提示开放客户端访问。
- Performance Advisor 报告 42 个未使用索引。项目目前处于早期 / 低流量阶段，未使用不等于冗余；未删除索引，需结合查询计划、外键约束和未来负载再评估。
- 本轮只修改候选分支客户端启动订阅时序并执行生产只读审计；未修改生产 Auth / Storage 配置、数据库结构、数据或 Edge Functions。PR #24 保持 Draft，未合并；本次提交尚未完成 Flutter Analyze / Tests / 构建验证。


### 2026-12-16：首页与短视频分页稳定性检查

- 复核首页、推荐、关注、直播及短视频数据读取：分页此前主要依赖 `created_at`，同一时间戳下记录顺序没有唯一排序条件，可能造成翻页时重复或遗漏。
- 已在候选分支 `lib/features/home/data/feed_repository.dart` 为普通首页、推荐流、关注流、直播流、短视频流和搜索结果增加 `id` 次级排序；推荐流保留点赞数、评论数、发布时间优先级，ID 仅作为最终稳定排序条件。提交：`9093d857a26756e384514277203c6fe175793538`。
- 静态复核底部导航：五个 Tab 均使用独立导航分支；重复点击当前 Tab 会发出刷新通知；Create Tab 重复点击不会重置编辑器所在分支。Shorts 刷新会回到首条并使旧请求 token 失效，降低旧请求覆盖新列表的风险。
- 当前仍未实现的可见占位：附近内容尚未接入定位和距离排序；商城频道仍提示目录 / 店铺 / 购物车 / 结算正在接入（虽然独立商城路由与部分页面已存在）；投屏、扫码入口仍为提示；Create 中作品集、直播、草稿箱入口仍为占位；Profile 的钱包、浏览记录、下载、客服、隐私入口仍为占位。不得将这些入口标记为已完成。
- PR #24 当前仍为 open / Draft，最新 head 为 `9093d857a26756e384514277203c6fe175793538`，GitHub 重新读取后报告 mergeable=true；新提交暂未返回关联的 pull_request workflow run。尚未执行代码合并。
- 本轮只修改候选分支 FeedRepository 并更新开发记录；没有执行生产数据库写入、支付、退款、Storage 配置或真实用户操作。

### 2026-12-16：商城 SKU 可售状态一致性修正（候选分支）

- 复核商品详情与购物车的 SKU 读取后，发现客户端此前没有读取 product_variants.is_active：商家停用某个 SKU 后，商品详情仍可能显示该规格；已加入购物车的停用 SKU 也可能仍显示旧库存，直到结账时才被服务端拒绝。
- 已扩展 ShopProductVariant / ShopCartItem 映射；商品详情保留 SKU 的 is_active 状态并仅允许选择 active 且有库存的规格，避免将全部停用 SKU 误判为无规格商品；购物车查询读取 SKU 的 is_active，并将停用或缺失规格标记为不可购买、可用库存视为 0。
- 新增单元测试覆盖停用 SKU 的购物车状态，并补充 active SKU 状态断言。
- 代码提交：2447c9649bc31c60667900410df44dba2a528ef5、a868ae8555087ca0263b427c94c063077a03d65a、feb4b11be572613d0c792e0a10fd7ad876e47cf0。
- 当前 PR #24 仍为 Draft / Open，未合并 main；最新候选 head 为 feb4b11be572613d0c792e0a10fd7ad876e47cf0。本轮尚未运行 Flutter Analyze / Tests，不能标记测试通过；生产 Supabase 未修改，未创建订单、扣款或退款。
- 商城当前具备目录、分类、搜索、商品详情、SKU、购物车、地址、订单预留 / 报价、卖家商品与订单基础页面；但生产支付渠道未配置，税费 / 运费地区规则需完整配置，Airwallex 资格与沙盒端到端仍未完成。因此商城交易闭环仍未达到上线标准。
- **CI 最新核验补充（2026-12-16）：** 提交 f273503361c43c3d2b945bbefa18723692983999 对应 Actions run 49737425523 / 49737420864；两个 validate job 均 failure，读取到的 steps 均为空，iOS / Android job 均 skipped。失败发生在 Runner 执行步骤之前，未得到 Flutter 编译或测试日志，不能据此判定代码通过或失败。
- **后续边界修正：** 为避免商品所有 SKU 均停用时，过滤后的空列表被误当成“无规格商品”并回退到商品主库存，详情查询改为保留全部 SKU 状态；详情页只允许选择 active SKU，若商品有 SKU 但没有可售规格，加入购物车按钮保持禁用。补充 inactive SKU 状态映射测试。对应提交：7bfd5a29c1ce2247863d18ecceafb402a5318be2、03394fd6b5141accd493e34185a05cd2e26dea01、d131dcc66382168138780147a1f5ed68ef49e2af。

### 2026-12-16：商城目录 SKU 选择入口修正

- 商品目录此前只查询商品主库存，没有读取规格库存；因此有规格的商品可能因主商品库存为 0 而被错误禁用快捷购买，也可能在目录快捷加入购物车时漏传规格 ID。
- 候选分支已扩展商品目录查询，读取可见规格的标题、SKU、价格、库存和启用状态；目录卡片对有可见规格的商品改为进入商品详情选择规格，不再直接写入无规格购物车行。库存可购买状态按规格库存判断；无规格商品仍按主商品库存判断。
- 新增单元测试覆盖可售规格与无可售规格的库存判断。
- 代码提交：`31f824e3fa5ffde3eb26e24404509f4001cfab9c`、`190dea10ab23e1e1f3ae60596ea4e3a4150919e7`、`3adf0d29014cad1b0c11f2e6e3d8c42d983d4572`。
- 生产只读核验确认：anon 对 `product_variants` 有 SELECT，但 RLS 只返回所属在售商品下 `is_active=true` 的规格；authenticated 买家同样只能读取有效规格，卖家可读取自己的规格。该权限设计保护了停用规格，但客户端无法从空结果区分“商品没有规格”与“所有规格均已停用”。因此全规格停用场景仍需通过安全的布尔投影 / 商品上架约束解决，不能仅靠当前客户端列表推断。未更改生产 RLS。
- 最新候选 head 为 `3adf0d29014cad1b0c11f2e6e3d8c42d983d4572`，PR #24 仍为 Open / Draft，未合并。该提交触发 Actions run `49737925830`；validate job 失败但 `steps=null`，iOS / Android jobs skipped，未获得 Flutter 编译或测试日志。新增测试尚未执行，不能标记为通过。


### 2026-12-16：购物车缺货处理与结算服务端库存审计

- 商品搜索查询补齐 `product_variants` 关联，避免搜索结果将有规格商品误显示为无规格商品。
- 购物车增加单项移除入口；数量更新和移除失败提供中英双语反馈；当规格已失效或购物车数量超过当前可售库存时，显示提示并禁用继续结算。
- 代码提交：`5f5cb7daaff466da8c71a852f48c62af329cf318`（购物车移除与结算保护）、`6a79a566de7d795afda17f98ad412116be09edaa`（商品搜索加载 SKU）。
- 对生产 `checkout_create_orders(uuid,uuid,text)` 的只读审计发现高优先级库存规则缺口：当 `cart_items.variant_id IS NULL` 时，函数直接检查并扣减 `products.stock_quantity`，没有确认该商品是否已有 `product_variants`。因此，带规格商品如果被构造为无规格购物车行，数据库结算函数可能绕过 SKU 库存和 SKU 价格，改用商品主库存/基础价格。前端修复不能构成安全边界。
- 当前没有对生产函数、库存或订单执行写入。此缺口必须通过新的数据库迁移在原子事务内修复：当商品存在任何规格记录时，空 `variant_id` 必须拒绝；选中的规格必须属于该商品且启用；同时保留产品行与 SKU 行锁和原有幂等预留逻辑。迁移需要先生成、审阅、在隔离环境验证，再部署生产。
- PR #24 仍为 Draft，候选分支 head 当前为 `6a79a566de7d795afda17f98ad412116be09edaa`。Actions Runner 仍未提供有效步骤日志，新增代码尚未通过 Flutter analyze / tests 验证。


### 2026-12-16：结算端强制 SKU 选择迁移（候选，未部署）

- 从生产数据库只读读取 `checkout_create_orders(uuid,uuid,text)` 的实际函数定义，并据此生成候选迁移 `supabase/migrations/20261216070000_require_sku_for_variant_products.sql`。
- 结算在锁定商品行后，如果该商品存在任何 `product_variants` 记录，而购物车行的 `variant_id` 为空，则抛出 `VARIANT_REQUIRED`，在库存扣减、订单行写入之前中止整个事务，避免绕过 SKU 价格和库存。所有规格停用时也会拒绝按商品基础库存下单。
- 迁移保留生产函数原有业务逻辑，并明确重申函数仅授予 `service_role` 执行权限。生产只读核验确认：`anon=false`、`authenticated=false`、`service_role=true`。没有在生产执行迁移或修改任何订单、购物车、库存。
- 候选迁移提交：`04f7592dded59d20ad840bf916acddfb92b06398`；随后修正 SQL 函数定义结尾分号：`b20f52069314e1acca49403709c2305246cb4d6a`。
- 验证限制：尚无隔离数据库执行迁移，也未运行 PostgreSQL 回归测试。该迁移必须在隔离环境验证成功后才能进入生产发布；旧购物车中无 SKU 的规格商品行将被结算拒绝，需要用户重新选择规格或移除商品。

- 后续校验：生产迁移列表确认最新已应用版本仍为 `20261216052412`，候选迁移 `20261216070000` 尚未应用，符合本轮不触碰生产数据库的安全边界。最新 PR CI run `49738715339` 的 `validate` job 失败且 `steps=null`，iOS / Android job 均 skipped；仍无 Runner 实际执行日志，无法据此判断迁移或 Flutter 代码测试结果。


### 2026-12-16：Create 持久化草稿箱第一阶段（候选，未部署）

- 新增迁移 `20261216073000_add_private_post_drafts.sql`：创建 `post_drafts`，保存作者、内容类型、标题、正文、可见范围、媒体对象路径/MIME/大小及时间；RLS 仅允许作者本人管理，匿名用户无权限。媒体路径必须位于作者自己的 Storage 目录。
- 新增 `CreateDraftRepository`：支持草稿列表、保存、更新、删除；媒体先上传至现有私有 `post-media` 桶，草稿表只记录对象路径，不公开媒体。
- Create 页面新增草稿箱入口、草稿列表、删除、重新打开编辑；编辑器可恢复标题、正文、可见范围和已保存媒体；增加“保存草稿”按钮。
- 发布保存过媒体的草稿时，复用已上传对象并补齐 `post_media` 元数据；发布失败不会误删原草稿媒体；发布成功后删除草稿记录，并尽力清理被替换的旧媒体。
- 新增 `test/features/create/create_draft_repository_test.dart`，覆盖草稿映射和纯文字草稿。
- 相关提交：`d6cc902`（草稿表迁移）、`8c0ea13`（草稿仓库）、`19d86cf`、`15df276`、`dad9579`、`c689c48`、`47bfd91`、`288e499`、`64d93d9`、`30cc621`（编辑器、媒体生命周期修复与测试）。
- 安全/验证边界：迁移尚未应用到生产，未创建真实草稿或上传任何用户媒体；CI 没有提供该最新提交的有效运行结果，Flutter analyze/widget tests 尚未实际执行。需要隔离数据库和设备验证后再发布。
- 尚未完成：自动定时保存、草稿冲突处理/多设备并发编辑、草稿媒体过期清理任务、图文多图/作品集/直播编辑流程。当前保存按钮为显式保存，不应描述为自动保存。

- 后续边界修正：草稿编辑更新若记录已不存在或不属于当前用户，现在会明确报错；发布草稿会将已有媒体正确登记进 `post_media`，并区分新上传对象与草稿原对象，避免失败回滚时误删草稿媒体。媒体清理失败按非阻断清理处理。补充提交：`a2dbc27`、`288e499`、`64d93d9`、`47bfd91`。
- 最新候选提交 `a2dbc270eeb29fd71899cf7ea97871b8ed00d7cc` 的 CI run `49739323412` 仍失败，`validate` job `steps=null`、无日志，iOS / Android job skipped。此结果不是代码测试失败的证据，也不是通过证据；当前无法实际执行 Flutter analyze / tests。


### 2026-12-16：图文多图读取与首页轮播（候选，未部署）

- 只读核验生产 `post_media`：现有字段包含 `sort_order`、`is_primary`、`object_path`、`media_type`；匿名 SELECT 仅允许关联公开帖子，authenticated SELECT 按公开、本人或关注关系可见策略控制。未修改生产 RLS 或 Storage。
- 候选分支的 FeedRepository 现在按帖子 ID 批量读取 `post_media`，依 `sort_order` 排序并优先使用 `is_primary` 媒体；每个对象仍通过 private `post-media` bucket 创建短时签名 URL。旧帖子在没有 `post_media` 行时回退到原有 `thumbnail_url / media_url`。
- FeedPost 新增有序 `mediaUrls`；首页图文卡片支持左右滑动多图、页码和圆点指示。Shorts 和搜索读取也复用相同媒体解析逻辑，视频仍以主媒体 URL 播放。
- 新增 FeedPost 多图映射测试。相关提交：`8a23efb351248d98283fe0f3c2586bfc87826893`、`07252c33014e714f71cbd276d28eeef30e8dec27`、`e61c797e0f1c9d16e22b46d003e08464e4ddff92`、`c8b393873ef54b17ff6d38cb6b83db6cd384a9df`、`f7c11083d558882d5d668941745a98f725429285`、`0278a76acfd2e2d3fcc7f63dd5248a5a5b52dec3`。
- 验证边界：GitHub 最近可读取的 Actions run `49740015117` 在 Runner steps 尚未生成时失败，`steps=null`，iOS / Android jobs skipped；这不是 Flutter 分析或测试结果。最新提交尚未获得有效 CI 结果；未在本地运行 Flutter。未创建测试帖子、未上传媒体、未修改生产数据库。
- 尚未完成：Create 编辑器的多图选择 / 上传 / 草稿媒体集合持久化；当前 Create 草稿仍只保存单个媒体对象。该功能不能标记为多图发布已完成。



### 2026-12-16：Create 图文多图发布与多图草稿（候选，未部署）

- 新增候选迁移 `20261216090000_add_multi_media_post_drafts.sql`：创建私有 `post_draft_media` 子表，按 `sort_order` 保存每张草稿图片的对象路径、MIME、文件大小及封面标记；RLS 仅允许作者管理自己的媒体记录，并校验媒体路径属于作者目录。迁移会将旧单媒体草稿回填为一条媒体记录，保留旧草稿兼容。
- Create 图文编辑器改为相册多选，最多 10 张；支持逐张移除、上下调整顺序，第一张作为封面。每张图片单独检查格式、空文件和 45 MiB 客户端上限。
- 发布时逐张上传私有 Storage，按顺序写入 `post_media`，首张设为 primary；发布失败会清理本次上传的全部对象，避免只清理第一张导致其他图片残留。
- 草稿仓库读取有序媒体子记录；保存草稿会上传并持久化整组图片；重新打开可恢复媒体列表，发布时复用已保存对象，不重复上传。旧单图草稿通过迁移回填和模型 fallback 兼容。
- 新增多图草稿映射测试，覆盖排序和封面标记。
- 相关提交：`e17659be4db662aa7a82c63f989492e3dcae1ae0`、`a0c0ca8d71b22623187c49fbde3094d0217d167a`、`2976d08b973002b0496217734b1a389e80612a6f`、`3fdfd9ca2b5e3a1e96347f2f93b726b561913c88`、`dc5faade9af089e29ec2d32d78276e914073a71a`、`7734f8cdac56e22a46c5720ae5c71e19c4bdfdf0`、`166175b128787537d1cd81f02089f271bf50033e`、`8b1bb6913a2f415b13e5fa45298b6df68fadb6de`。
- 验证边界：迁移尚未应用到生产；没有创建真实帖子或上传用户图片；Flutter analyze / tests 尚未实际执行。需要隔离 Supabase 数据库验证迁移、RLS、草稿替换与发布失败回滚，再进行设备验收。CI Runner 未提供有效执行步骤前，不标记测试通过。
- 当前多图能力仍有边界：Create 编辑器支持多图发布与草稿恢复；首页图文卡片支持轮播。Shorts 仍是单视频播放，不支持多视频集合；作品集/图集型独立内容类型尚未完成。


- 多图草稿替换补充保护：先确认草稿归属，再插入新媒体记录并更新草稿主记录；旧媒体记录删除失败时保留旧记录和对象，不提前清理旧文件；新媒体写入失败时按新记录 ID 回滚，并清理本次新上传对象。该处理仍需在隔离 Supabase 环境做故障注入验证。

- 后续补充提交：`8ca5f237c7ac31222283278e3c74bc56ecbb2bfd`（旧单图草稿兼容测试）、`a9fd7095d1a7b9c8dcaa401677977be0e596efe8` 与 `66d7a3219203646f201d777b7e8a9745ad45da2d`（草稿媒体替换失败回滚与旧文件保留策略）、`b0c8cf48cc5f4ce9c2a699ddd5dcb574cc2aed0f`（进度文档）。PR #24 当前仍为 Open / Draft；本次最新提交尚未触发可读取的 Actions run，Flutter 测试状态仍未知。

- 编辑已保存的多图草稿时，现在也可直接调整图片顺序、切换封面或移除单张图片；重新保存时按新顺序替换媒体记录。对应提交：`14ad403b484e0e28792c519deeb6b078dedc182d`。


### 2026-12-16：作者作品集与视频合集第一阶段（候选，未部署）

- 新增候选迁移 `20261216100000_add_post_collections.sql`：以 `posts.content_type='collection'` 作为合集主内容，新增 `post_collections` 类型元数据表和 `post_collection_items` 有序明细表。支持普通作品集（图文、文字、视频、直播回放、商品内容）和视频合集（短视频 / 长视频）。
- 新增 `save_post_collection` 数据库函数，在一个事务中创建或更新合集主帖、类型元数据和有序作品关联；仅允许作者把自己发布的合规作品加入合集，最多 50 件，拒绝重复作品、跨作者作品和超出合集可见范围的私密作品。
- 新增 RLS：公开合集可供访客读取；关注者可见合集遵循关注关系；私密合集仅作者可读。合集明细同时要求合集和其中作品对当前访客可见，写入仅限合集作者。
- Create 增加「作品集 / 视频合集」入口，可选择本人已发布作品、设置标题/简介/可见范围、调整合集顺序并保存。个人主页作品网格和首页动态中的合集卡片可打开合集详情。
- 新增合集详情页面，按保存顺序展示作品标题与类型。
- 验证边界：候选迁移尚未应用到生产；没有创建真实合集或修改用户作品；未运行 Flutter Analyze / Tests，也未在隔离 Supabase 环境执行迁移/RLS/RPC 测试。当前详情页先展示有序作品列表，尚未接入逐条作品播放/完整作品详情跳转；合集编辑入口和封面管理仍待完成。PR #24 仍保持 Draft，未合并。


### 2026-12-16：合集编辑、封面和视频连续播放（候选）

- 合集增加封面作品字段，封面必须属于当前合集；未指定时自动使用第一件作品。创建/更新 RPC 一次性写入合集主帖、合集类型、封面与排序明细。
- 合集编辑页面可回填原有标题、简介、可见范围、类型、作品顺序和封面；保存时继续由数据库校验作者归属与可见范围。
- 合集详情读取作品媒体并为私有 Storage 对象生成短时签名 URL；显示合集封面与作品缩略图。
- 视频合集详情增加顺序播放控件，支持上一个、下一个、播放/暂停，当前视频结束后自动切换到下一条；应用进入后台时暂停。
- 编辑入口只向合集作者显示。
- 尚未应用迁移或执行数据库 DDL；Flutter 静态分析、自动化测试与设备播放验收仍未完成。
- 首页合集卡片已接入封面解析：通过合集封面作品读取对应媒体，仍使用原有私有 Storage 签名 URL 流程；访客能看到的合集与封面作品可见范围由数据库 RLS 共同约束。
- 写入安全收口：合集明细表仅向客户端授予 SELECT，撤销客户端直接 INSERT/UPDATE/DELETE；所有创建/编辑经受限 RPC 完成。RPC 使用固定 search_path、显式校验登录身份、作者归属、作品类型、可见范围、封面归属与数量，避免合集表之间相互引用导致 RLS 递归。
- 视频播放器补充：用户手动暂停后，应用从后台恢复不会擅自自动播放；用户主动切换到下一条/上一条后恢复连续播放。
- 最新候选分支已更新至合集编辑、封面和播放器代码；GitHub Actions 最近一次 validate job 在没有分配 runner（runner_id=0、steps 为空）时即失败，iOS/Android 作业跳过。该运行没有执行编译或测试，不能作为代码通过或失败的判断。当前环境也没有本地 Flutter/Dart SDK。
### 2026-12-16：个人主页作品封面补齐（候选）

- 个人主页「我的作品 / 私密 / 喜欢 / 收藏」列表查询补齐媒体元数据；按 `post_media` 的封面标记与排序解析图片封面，兼容旧帖 `thumbnail_url / media_url`。
- 视频和短视频网格只读取缩略图，不把视频文件 URL 当图片解码；合集读取其指定封面作品。私有 `post-media` 对象仍通过短时签名 URL 读取，未向客户端暴露对象路径。
- 作品网格改为封面优先展示，保留作品标题、视频标识和合集标识；无可用封面时回退类型图标。
- 相关提交：`8678bca78d443bbc84013ec9ad77cb2ff8586990`、`b8963b18fd3589e7b66edc6421359c2288f92322`、`7d87196e3183abd069c1bccf281c8334c6d3d6ef`、`3db7498ce94f7d386bb17504412c8b17e00b48f2`。
- 验证边界：尚未运行 Flutter analyze / tests 或设备检查；未对生产 Supabase 执行迁移或数据写入。需重点验证不同内容类型、私密作品、合集封面和 Storage 签名 URL 的实际显示。
### 2026-12-16：统一作品详情入口第一阶段（候选）

- 新增 `/posts/:postId` 统一详情路由与 `PostDetailScreen`，按当前 Supabase RLS 读取单条作品，复用 FeedRepository 的媒体解析与私有 Storage 签名 URL。
- 首页动态卡片可点击进入作品详情；合集仍进入独立合集详情。个人主页「作品 / 私密 / 喜欢 / 收藏」网格中的普通作品可进入统一详情，合集继续进入合集详情。
- 详情页支持作者信息、标题、正文、多图展示、视频播放/暂停、点赞、评论和收藏；点赞/收藏/评论在未登录时通过现有登录弹窗要求登录，公开内容浏览不强制登录。
- 视频页面不在进入详情时自动播放；应用进入后台时暂停，回到前台不擅自恢复播放。
- 相关提交：`4c9767ff1dd266385e58b9dc35556bd01cbe16ce`、`417a9cf2080560a4a07f1c6c0cc01a1ba038609b`、`af765763cd04572df26c83c9ef67acce8ac51ac8`、`93437163f9755551758843b144eb98543481d3e1`、`1730907735f8a19999b655baccb19335d880c4e6`、`7dd962dbf63d0e88298ad91d56fefe50abbc28fa`。
- 验证边界：尚未运行 Flutter analyze / tests 或设备验收；尚未验证各种帖子类型的 RLS 可见性、视频解码、评论写入和私有媒体签名 URL。未修改生产数据库，PR #24 仍为 Draft。

- 详情入口继续统一：搜索结果不再使用独立的简化弹窗，而是跳转统一作品详情；搜索中的合集仍跳转合集详情。
- 修正视频媒体与缩略图混用：FeedPost 分开保存可播放媒体 URL 与缩略图 URL；首页卡片和搜索结果只用缩略图渲染视频预览，Shorts / 详情播放仍使用可播放媒体 URL，避免把视频文件交给 Image.network 解码。
- 补充提交：`0110197b005f3cb563bd6620f51c34945037e1e0`、`0325c6d0a9c029fc5fc43840687d2af2cfdb6597`、`1e62d8bfb88bcaf9b6466a3c0ee9ed2feb282983`、`0150e0e44d60e7a2b212cca8589df10918099f677`、`98a8b76fff5c64de051b0ff942cfdf90205a7545`。
- 仍需验证：不同内容类型媒体映射、合集封面、视频缩略图与播放地址、登录态切换、评论计数及设备端播放器生命周期。

- 合集详情中的每件作品现在可点击进入统一作品详情；视频合集原有连续播放控件保留。
- Shorts 右侧操作栏新增「详情 / Details」入口，跳转统一作品详情；跳转期间暂停当前短视频，详情页返回后仅在跳转前正在播放且页面仍处于前台时恢复，避免两个播放器同时出声。
- 相关提交：`63dc5f0b5efa0f67f7f69d31525983dc67206726`、`6257fa2a3e1e1641ecf31997140442fcc503aefd`、`b8c79e66485d321f531e34bd661c453f9c6717fd`。
- 新增 FeedPost 单元测试，确认视频可播放地址与缩略图地址分别映射，避免后续改动再次混淆；提交：`924efe7240796e458cec8d73b25df5e5df37073d`。测试文件已更新，但尚未实际执行 Flutter 测试。

### 2026-12-16：私信与通知请求竞态保护（候选）

- 会话列表、互动通知列表和单聊消息加载增加请求代次校验；较早发起但较晚返回的请求不能覆盖较新的刷新结果。
- 账号切换时递增请求代次并清空当前会话消息；单聊页面销毁时也使未完成请求失效。标记已读和滚动定位前再次确认请求代次与当前账号，降低账号切换期间旧请求继续影响新会话界面的风险。
- 只读核查生产 Supabase：conversations、conversation_members、messages 的读取策略均限制为 authenticated 会话成员；消息插入要求发送者等于 auth.uid() 且为会话成员。私聊、群聊创建和标记已读使用受限 RPC；消息插入触发器会更新会话时间戳。
- 本轮未修改生产数据库、未创建真实会话或发送消息。
- 验证边界：未运行 Flutter analyze / tests / build，未完成两账号设备实测。仍需验证账号快速切换、实时订阅重连、跨成员消息隔离、群聊已读语义和大量会话下的最后消息预览完整性。PR #24 继续保持 Draft，未合并。
- 代码提交：f1ec6c0664b58637b6ecc6adf6602273b1cc1ba2、225d641dc8d9f602050834d8e40af69657d9f4f6。

### 2026-12-16：游客路由与登录态切换复核（候选）

- 复核主路由：五个底部主页面均由 StatefulShellRoute 提供，未设置全局登录重定向；登录弹窗可关闭，访客可以继续停留在原页面。发布、点赞、评论、关注、私信、收藏等操作按需触发登录门槛。
- Create 页面访客可浏览内容类型入口；打开编辑器、草稿箱和创建合集时才要求登录。Profile 访客可浏览个人主页外壳与语言/设置入口；账户资料、作品数据和账户功能按登录状态处理。Messages 访客看到登录提示，不会被全局 AuthGate 拦截。
- Android Manifest 与 iOS Info.plist 均注册 `com.example.likedo` 自定义 URL scheme；Supabase Flutter 使用 PKCE，注册、密码重置复用 `com.example.likedo://login-callback`。但 Supabase Dashboard 的 Redirect URLs 白名单及真实邮件回跳仍未实测。
- 修复首页 Following 动态的账号切换边界：原处理只在退出登录时清空列表，已登录账号直接变更时可能保留前一账号的关注动态。现在按用户 ID 变化使旧请求失效、清空旧列表，并在新账号登录时重新加载。
- 未修改生产 Supabase；未发送验证邮件或创建测试账号。Flutter analyze / tests / build 与 Android/iOS 深链真机验收尚未执行。
- 代码提交：`61adf29eafba7e317f83ed9094dbeb1bb6af1904`。


### 2026-12-16：商城购物车与结算账号隔离修复（候选）

- 购物车页面现在监听 AuthService 的用户身份变化；账号切换时立即清空上一账号的购物车 UI、使旧请求失效，并为新账号重新加载。
- 购物车读取结果只有在请求代次和当前用户 ID 均未变化时才允许更新页面；数量修改、移除操作完成后也会复核原操作账号，避免旧操作刷新覆盖新账号页面。
- 结算页现在在账号变化时清空收货地址、选中地址和已创建订单结果，重置幂等键并取消旧请求对 UI 的写入资格；地址读取、订单创建及正式报价回写均检查请求代次和当前用户 ID。
- 收货地址仓库改为在查询开始时捕获用户对象，避免异步期间重复读取 currentUser 导致登出竞态空引用。
- 本轮只修改候选分支代码，没有创建真实订单、预留库存、修改生产 Supabase 或触发真实支付。
- 验证边界：已从 GitHub 回读确认三处保护代码已写入；最新提交尚无可读取的 Actions workflow run。当前环境无 Flutter/Dart SDK，未运行 analyze、tests、build 或设备端双账号切换验收。PR #24 继续保持 Open / Draft，未合并。
- 代码提交：`e3b6241c7d3e556358d7a5e62048c3d7b2b81eed`、`049db4a723412e2b39970e24ab7dc669dbb0c298`、`1dbcf7eec74e2cfdeb0af0ee1395dd1998f63e6f`。


- 商城账号隔离复核继续扩展：订单列表和收货地址列表也增加身份变更监听与请求代次校验；账号切换时替换列表 Future，使旧账号的异步返回不能继续显示在新账号页面。相关提交：`59df02e6037298f13edc7c44b52bf7f76a6b2e66`、`37481dc1dcd1713d39e8cf05df0f062d46efd6f4`。


### 2026-12-16：商家端与售后账号隔离复核（候选）

- 商家订单、售后申请（买家与卖家模式）、商家商品列表和商品规格列表均增加 AuthService 身份变化监听与请求代次校验；切换账号后使旧列表请求失效，不允许旧账号结果回填当前页面。
- 商家订单的备货、发货操作以及售后审核操作，在确认弹窗后和异步操作完成后再次校验原操作账号；账号切换后不再刷新新账号页面或显示旧操作结果。
- 商品新增/编辑、图片上传及规格新增/编辑/删除增加账号一致性检查；账号切换后中止后续步骤，避免把上一账号编辑流程继续用于新账号会话。
- 本轮仅更新候选分支 UI 与异步状态保护，没有执行真实发货、售后审核、库存修改或生产数据库操作。
- 验证边界：代码已提交并将回读核对；Flutter analyze / tests / build、卖家与买家双账号真机验收仍未执行。PR #24 保持 Draft、未合并。
- 代码提交：`3022e67cfbcfd06c009f5e3564f6668cd7ece07d`、`e2713fc52d38e13975dbfe50b811d08d9f1ab3bc`、`bc076fb36819342447be18a80c3b53850786063b`、`02af455986ddbee22a7992b8af0829d888b5bcb5`、`fix-cleanup`。


### 2026-12-16：地址与买家订单操作的账号切换保护补强

- 复核发现，收货地址页面此前只保护了列表读取，编辑弹窗、保存、设为默认和删除仍可能在账号切换后继续显示旧操作结果。本轮补齐用户 ID 校验、忙碌状态重置及异步返回校验，并确保表单控制器在退出路径释放。
- 购物车数量修改和移除操作的失败提示增加原用户校验，避免旧账号请求失败后在新账号会话弹出提示。
- 买家订单的取消、退款申请和售后申请增加账号一致性校验；账号切换后不再显示旧请求结果或刷新新账号页面。退款界面仍只提交申请，不代表已向支付渠道退款。
- GitHub Flutter CI 曾对提交 `950f5eecb46981e40cdace32f8c82fa86ed3d82d` 报告 validate job failure；重跑后仍失败。该 run 的日志下载接口返回 BlobNotFound，无法确认失败发生于 analyze、test、NDK 还是 APK build 阶段，因此不臆测原因。新提交将触发后续 CI 检查。
- 本轮未执行真实订单支付、退款、发货或生产数据库写入；PR #24 仍保持 Draft，未合并。
- 代码提交：`47067ca88fbd04f66e4bda19d2ec67bdbd5a846f`、`058dd38917a49247e41e78cfa65f43e130ce186f`、`03c2fb6430a5d6e65fe35ee636a3dda2a55d945d`。


- 商城操作链路继续补强：收货地址的编辑、保存、设为默认、删除均绑定发起时的用户身份；买家订单的取消、退款申请、售后申请增加身份复核；商品详情和商城列表的加入购物车操作在异步完成后复核当前账号，避免旧账号操作在新账号界面显示成功/失败提示。
- 最新代码提交：`47067ca88fbd04f66e4bda19d2ec67bdbd5a846f`（地址）、`058dd38917a49247e41e78cfa65f43e130ce186f`（购物车提示）、`03c2fb6430a5d6e65fe35ee636a3dda2a55d945d`（订单操作）、`f32cefbbaaf59dba7c585f7f598d0465e9ad8101`（商品详情）、`e52b16c19ff40a761a5c3697c06e5e99a560c413`（商城列表）。
- CI 复核：提交 `03c2fb6430a5d6e65fe35ee636a3dda2a55d945d` 的 Flutter CI validate job 再次失败，日志接口仍返回 BlobNotFound，job step 明细为空，当前无法判断具体失败步骤。不能据此认定本轮代码本身导致失败，也不能认定代码通过。待后续可访问的 CI 结果或本地 Flutter SDK 验证。


### 2026-12-16：商城数据仓库与商品 SKU 权限复核

- 购物车更新现同时按捕获的用户 ID 限定行，不只依赖购物车查询阶段的用户过滤。
- 商家商品仓库的商品列表读取改为一次捕获 seller ID，消除连续读取 currentUser 的空引用/身份切换窗口。
- 商家 SKU 列表读取、新增/编辑/删除前增加商品归属核验；数据库 RLS 仍是最终权限边界，客户端核验仅作纵深防护。
- 对生产 Supabase 做只读 RLS 审计：products 的公开读取仅限 active 商品，authenticated 可读取自己的商品；product_variants 的 anon 读取仅限 active SKU，authenticated 可读取 active SKU 或本人商品的 SKU；SKU 新增、更新、删除策略均要求父商品 seller_id = auth.uid()；cart_items 的读取、更新、删除均按 user_id = auth.uid() 限定，插入和更新还验证商品状态及库存/SKU 可售状态。没有执行任何生产 DDL/DML 或权限变更。
- 最新代码提交：`17fd611729e55d97bd53dbfac01b57acfffd00a7`、`703c1eedee597e2e12538aaa303c9b290e7672f7`。
- CI 状态仍为失败且日志不可读取：最新可见 PR run #771 的 validate job failed，iOS/Android 后续任务 skipped；未获得任何可证实的 analyze/test/build 通过结果。PR #24 继续保持 Draft、未合并。


- 商城数据仓库进一步收紧：购物车更新在查询阶段捕获用户 ID 后，更新 SQL 也显式追加 `user_id = captured_user_id`；卖家商品列表只读取一次当前用户；SKU 管理先核验父商品归属，客户端检查作为数据库 RLS 之外的纵深防护。
- CI 可观测性改进：为依赖安装、Flutter analyze、测试、Android NDK 安装及 APK 构建保存日志，并在 validate job 成功或失败时尝试上传 diagnostics artifact。此改动是为解决当前 GitHub Actions 日志下载返回 BlobNotFound 的排障盲区，不代表 CI 已通过。
- 相关提交：`17fd611729e55d97bd53dbfac01b57acfffd00a7`、`703c1eedee597e2e12538aaa303c9b290e7672f7`、`50efdf0c9e870ee17087fe70f6c882d4765c262e`、`f187cd5b9126e64fdcd1363d092952fd4ed07ed9`。


- 商城商品图片存储只读审计：生产 `product-media` bucket 为 public，限制 10 MiB，MIME 白名单为 JPEG / PNG / WebP；上传、更新、删除策略按对象路径首段的 seller UUID 限定。卖家端使用 public URL 与当前 bucket 配置一致。本轮在客户端补充 10 MiB 文件大小上限校验，避免上传明显超限文件；没有修改 bucket 或 Storage policies。
- 图片上传校验提交：`f7b6bc7f838f524a4bc5350550d31a546cad20ae`。


- CI 诊断归档方案已提交，但最新 run #783（head `a19ca5a`）仍在 validate job 失败，且 GitHub 未提供 job steps、日志或 diagnostics artifact。因此失败点仍无法定位，不能宣称 Flutter 分析、测试或构建通过；该诊断归档方案也尚未得到验证。
- 当前 PR 元数据报告 mergeable=false，继续保持 Draft / 未合并；需先解决 CI 与潜在分支冲突，再做整体验收。


### 2026-12-16：卖家订单状态更新错误处理

- 复核 `seller-orders` Edge Function：订单行先按经身份验证的 seller UUID 过滤，后续订单与物流信息通过 service-role 查询；发货/备货操作先验证卖家确实拥有该订单的订单行。没有发现客户端可直接指定 seller_id 越权读取/操作的路径。
- 修复备货与发货流程中忽略订单主状态更新错误的问题：若 shipment 写入后订单状态同步失败，函数现在返回明确的 `ORDER_STATUS_UPDATE_FAILED`，并记录服务端错误，不再错误地向客户端报告完整成功。该函数尚未部署到生产，真实发货未执行。
- 代码提交：`c877bae207bb4aba25fa27c80a0145f70c26a88e`。
- 分支同步审计：PR #24 候选分支相对 main 为 ahead 473 / behind 8，GitHub 当前报告 mergeable=false。main 后续 8 个提交涉及 CI workflow、AuthService、HomeScreen、ProfileScreen 以及一项随后被撤销的测试文件；候选分支这些页面/服务已包含更完整的 LikeDo 集成实现。尚未执行合并或强推，避免覆盖 main 上的更新。


- Supabase 线上 Edge Functions 只读核对：生产项目当前已存在 ACTIVE 的 `seller-orders` v2（verify_jwt=true）与 `order-after-sales` v4（verify_jwt=true）。线上代码通过 JWT 校验并按 seller/customer UUID 过滤数据；售后创建 RPC 仅授予 service_role 执行权限，Edge Function 验证用户后才以 service role 代入真实 user UUID 调用。候选分支对 seller-orders 的状态更新错误处理补丁尚未部署，线上函数仍是 v2 原代码。本轮没有部署、替换或调用真实发货/售后写操作。


- CI 排障新增独立 `runner-health` job（ubuntu-24.04），只执行 runner 元信息、磁盘空间和 Git 版本探测，不依赖 Flutter validate。目的在于区分 GitHub runner 启动/基础环境故障与 Flutter 依赖、分析、测试或构建失败；等待本次 workflow 结果后再判断，不预设原因。


### 2026-12-16：商城支付与 CI 运行环境复核

- 生产 Supabase 只读核对：`orders`、`order_items`、`order_shipments`、`order_return_requests`、`payment_transactions`、`refund_records` 均启用 RLS。订单、支付交易和退款记录的客户端 SELECT 策略按 customer_id 限定；卖家订单及售后通过 JWT 校验后的 Edge Functions 以 service role 查询，并在服务端按 seller_id 过滤。
- 生产 `checkout-create-order` v1 和 `customer-request-refund` v2 已启用 JWT 验证。订单创建 RPC 与退款请求 RPC 均仅允许 service_role 执行；退款 Edge Function 明确返回 `provider_refund_started: false`。当前支付仍是 estimate-only / 退款申请记录，不是已接通支付渠道的真实收付款。
- CI run #788 新增的独立 GitHub runner probe 也在没有任何 step 记录的情况下失败，且 validate job 同样 steps=null；日志接口返回 BlobNotFound，未生成 artifacts。由于与 Flutter 无关的基础 runner job 也失败，当前证据更偏向 Actions job 启动/运行环境或日志可观测性问题，不能归因于 Flutter 源码，也不能宣称构建通过。
- PR #24 仍 Draft、未合并；候选分支相对 main ahead 473 / behind 8，GitHub 报告 mergeable=false。暂不进行强推、合并或覆盖 main。

- 对 run #788 的失败任务执行了一次 GitHub 原生 rerun；重跑后 `runner-health` 与 `validate` 仍均在无 steps / 无日志的状态下失败，iOS/Android 后续任务跳过。当前不是可定位的 Flutter analyzer/test 错误；需待 Actions job 能正常启动并提供日志后再继续源码级 CI 修复。

- 最新 head `139fdeb` 对应 CI run #791 再次失败：独立 runner-health 和 validate 两个 job 均无 steps 记录，iOS/Android job 跳过。该现象重复出现，当前无法通过现有 GitHub Actions 连接器取得底层日志；不应把失败归咎于具体 Dart/Flutter 文件。


## 商家中心导航补齐（2026-12-16）
- 代码审查发现：已登录商家进入商品管理页后，原先没有进入卖家订单列表的入口；进入卖家订单列表后，也没有进入卖家售后处理页的入口。路由本身已存在，属于页面导航缺口。
- 已在商家商品管理页顶部加入「订单管理」入口，在卖家订单页顶部加入「售后处理」入口；沿用既有路由和登录态，不新增数据库权限或服务端行为。
- 修改文件：`lib/features/shop/presentation/seller_products_screen.dart`、`lib/features/shop/presentation/seller_orders_screen.dart`。
- 本轮仅提交候选分支；尚未运行 Flutter Analyze / Tests / 设备验收。生产 Supabase 未作任何写操作，未触发真实发货或退款。


## GitHub Actions 免费额度核实（2026-12-16）
- 仓库元数据确认 `Binn-Luo/likedo-app` 当前为 Private 仓库，适用 GitHub Actions 私有仓库免费计算额度与存储配额规则；本轮没有访问到账单/用量明细，因此不能确认本月额度是否耗尽。
- 最新候选分支 push run #795（run id `49751007104`）中，`validate` 与独立 `GitHub runner availability probe` 均以 failure 结束，GitHub 返回两个 job 的 `steps=null`、`logs_url=null`；日志下载返回 `BlobNotFound`，artifacts 为空。run #791 同样出现该现象。
- 由于没有可用 job 日志、step 元数据或账单用量证据，当前不能把失败定性为超出免费额度，也不能排除额度/计费限制、Actions 服务/runner 调度或仓库设置因素。不得据此宣称 Flutter Analyze、Tests 或 APK 构建成功/失败。
- 候选 workflow 与 main 的差异目前仅涉及 `.github/workflows/flutter-ci.yml`：候选分支增加了 runner-health 探针及 Flutter 命令诊断日志上传。main 相对共同基点的 8 个提交也只改动该 workflow；PR #24 仍因同一路径两侧均新增而报告 mergeable=false。尚未执行合并、强推或覆盖 main。


## 卖家发货重复操作防护（2026-12-16）
- 复核卖家订单页发现：多商家订单中，只要其他商家尚未全部发货，订单主状态仍可能是 processing；已经发货的商家因此仍会看到发货按钮。
- 已在客户端按该卖家的 shipment_status 隐藏备货/发货操作，并明确提示物流信息已锁定。
- 已在 `seller-orders` Edge Function 增加服务端二次检查：该卖家 shipment 已为 shipped / delivered 时，拒绝重复发货并返回 HTTP 409（`SHIPMENT_ALREADY_DISPATCHED`）。该候选函数未部署到生产。
- 修改提交：`f2122093ddeb4b70e625d58a65d595dc1db28e23`（卖家订单 UI）、`0915cbd28157110250f4d35692c018b516606b97`（Edge Function）。
- 说明：当前服务端检查可阻止常规重复点击/重试；并发请求的最终原子性仍需数据库事务/RPC 进一步保障。未执行真实发货、生产数据库写入或 Edge Function 部署。Flutter 分析、测试和设备验收仍未运行。


## 买家订单售后入口完整性修复（2026-12-16）
- 复核买家订单页发现：订单卡片只展示前三件商品，其余商品仅显示“另有 N 件商品”，但售后申请按钮只附着在已展示的商品行上，导致同一订单中第 4 件及之后的商品无法从订单页发起售后。
- 已调整为展示订单中的全部商品行，并为每件商品显示对应售后申请入口；移除原先容易造成误解的“另有 N 件商品”摘要。
- 修改文件：`lib/features/shop/presentation/orders_screen.dart`。
- 提交：`3c0cf71c5d7f394f45ca6686fe0f634c8f797639`。
- 仅修改候选分支 UI；未触发真实售后申请、退款或生产数据写入。Flutter Analyze / Tests / 设备验收尚未运行。


## SKU 必选规则与结算错误提示对齐（2026-12-16）
- 复核 `20261216070000_require_sku_for_variant_products.sql` 发现：商品存在规格记录时，数据库结算函数会拒绝不带 variant_id 的普通商品行，并返回 `VARIANT_REQUIRED`，避免绕过 SKU 级价格和库存。
- 原 `checkout-create-order` Edge Function 未把 `VARIANT_REQUIRED` 列入已知业务错误，导致其被包装为通用 500 `CHECKOUT_FAILED`；结算页也没有专属提示。
- 已将该错误加入 Edge Function 的业务错误映射，并在结算页提示买家返回购物车选择具体 SKU。
- 修改提交：`adc2aa9114d696bada4027349eea63002b45c21c`（Edge Function）、`72713be931ce29a7422a0c5d8e522ec16f4842e7`（Flutter UI）。
- 仅候选分支修改；未部署 Edge Function、未应用数据库迁移、未创建真实订单或扣款。Flutter 分析、测试与设备验收尚未运行。


## 商家库存字段口径说明（2026-12-16）
- 复核商品/SKU 库存生命周期：无规格商品由 `products.stock_quantity` 扣减与返还；有规格商品由对应 `product_variants.stock_quantity` 扣减与返还。订单创建时预留，买家取消或超时释放时返还；订单行保留规格快照，SKU 被订单引用时由外键限制删除。
- 原商家商品编辑页与规格编辑页均只显示“库存数量”，容易混淆基础库存和 SKU 可售库存。
- 已将商品编辑字段标注为“基础库存（无规格商品使用）”；SKU 编辑字段标注为“可售库存（不含已预留订单）”，并补充预留、取消及超时返还说明。
- 修改提交：`98335980cb5bcab9ba336a6936750a1e94458053`（商品基础库存文案）、`2d0aeaaf4386ce354a48eb8a244d3ce948ab78ba`（SKU 可售库存说明）。
- 仅候选分支修改；未部署、未应用新迁移、未操作真实订单。Flutter analyze/test/build 和设备验收尚未运行。


## 下架商品购物车可见性修复（2026-12-16）
- 通过生产 Supabase 的只读 `pg_policies` 查询确认：商品 SELECT 策略仅允许读取在售商品或卖家自己的商品；买家购物车 SELECT 虽允许读取自己的 cart_items，但购物车查询使用 `products!inner`。因此，卖家下架商品后，买家自己的购物车行仍存在，却会因关联商品受 RLS 隐藏而从购物车查询结果消失，用户无法在购物车看到并移除该商品。
- 已在候选分支新增迁移 `20261216110000_allow_cart_owners_to_read_unavailable_products.sql`：仅允许已登录用户额外读取自己购物车中引用的商品；仍不向其他用户或游客公开下架商品。该策略通过只读的 owner-scoped cart_items SELECT policy 判断，不递归查询 products。
- 购物车模型读取商品 status；商品下架时标记为不可用，禁用继续结算，并提示用户移除。SKU 不可用提示同步改为“商品或规格已下架”。
- 修改提交：`69ea59a69efeb53bcf18d642f9f73f639392b4ce`（候选迁移）、`3242a7ce851728e6f5df936c47dda6e8535d9218`（状态模型与查询）、`7fd542cc46141d14b827e9bdee2051199994b2e9`（购物车提示）。
- 已从生产数据库只读核实现有 RLS policy；未应用该迁移、未修改生产策略、未写入生产数据。Flutter analyze/test/build 和端到端购物车验收尚未运行。


## 多商家订单与库存释放生产核验（2026-12-16）
- 订单结构核验：结算 RPC 按币种创建买家主订单，不按商家拆成多个买家订单；同一订单的 `order_items` 保留各自 `seller_id`。卖家订单 Edge Function 仅返回当前卖家的订单行，并按 `order_id + seller_id` 维护独立物流记录。
- 主订单状态在全部商家物流均为 shipped/delivered 后才转为 shipped。买家取消函数只允许取消 pending_payment 主订单，并对该订单全部商品行释放预留库存；当前没有“只取消某一个商家子单”的接口，避免误把部分取消当成整单取消。
- 生产 Supabase 只读检查确认定时任务 `likedo-release-expired-checkouts` 已启用，每分钟运行；最近 10 次执行均为 succeeded。生产数据库中的 `checkout_create_orders`、`customer_cancel_checkout_order`、`release_expired_checkout_reservations` 函数存在，库存释放函数与取消函数都先锁定主订单，再释放其全部订单行，并以 `reservation_released_at` 防止重复释放。
- 发现重要的迁移追踪差异：生产数据库已存在 `reservation_released_at`、`order_items.variant_id`、`order_shipments` 等结构，但 `supabase_migrations.schema_migrations` 中查不到候选仓库对应的 `20261214010100` 库存预留迁移及 `20261216070000` SKU 必须选择迁移记录。可能是历史上通过手工 SQL 或其他迁移路径落库；目前不能据此断言具体来源。**不要直接补写迁移历史或重放迁移**，需先做完整 schema diff 和迁移来源核对，避免生产重复 DDL 或状态漂移。
- 本轮只读核验，未修改生产数据库、未创建/取消订单、未改变库存。当前仍无真实支付。


## 生产商城 Schema Diff 与权限复核（2026-12-16）

- 本轮对生产 Supabase 执行只读核验：商城核心表、字段、索引、约束、RLS policies、关键 RPC 执行权限与迁移历史；未执行 DDL / DML、未部署 Edge Function、未生成订单。
- 核心订单表、购物车、商品 / SKU、地址、物流、售后、支付交易与退款表均存在；本轮查询到的这些表均启用了 RLS。客户订单 / 支付 / 退款读取按 customer_id 限制；卖家物流和售后读取按 seller_id 或 customer_id 限制。产品与 SKU 的目录读取区分 anon 在售内容与 authenticated 自有内容；购物车行仅允许 authenticated 读取本人数据。
- 关键 RPC 的权限核验：checkout_create_orders、customer_cancel_checkout_order、release_expired_checkout_reservations、customer_request_refund、create_order_return_request 均未授予 anon / authenticated 直接 EXECUTE，仅 service_role 可执行；其中前三个库存 / 订单函数及退款函数使用 SECURITY DEFINER，当前权限边界为服务端调用。生产 cron 任务仍为每分钟执行库存超时释放。
- 索引和约束核验确认：购物车用户 / 商品 / SKU 唯一选择约束、订单幂等键、订单号唯一约束、SKU 外键、每个订单每个卖家唯一物流记录、每个商品行最多一个未关闭售后申请等结构均存在。
- **发现需阻断真实 SKU 结算的生产差异**：生产 checkout_create_orders 函数当前版本在购物车 variant_id IS NULL 时直接按 products 基础库存扣减，没有检查该商品是否存在 SKU；候选迁移 20261216070000_require_sku_for_variant_products.sql 已加入 VARIANT_REQUIRED 检查，但该版本未出现在生产 migration history，且生产函数定义仍未包含该检查。因此当前生产结算 RPC 仍可能让有 SKU 的商品绕过 SKU 价格 / 库存，不能将 SKU 必选保护视为已上线。候选 Edge Function 的错误映射和 UI 提示也不能替代生产 RPC 修复。
- **发现全球税费 / 运费报价尚未落地**：候选迁移 20261214020300_order_pricing_engine.sql 定义的 commerce_currency_metadata、commerce_tax_rules、commerce_shipping_rates、commerce_product_tax_categories、order_pricing_quotes 及 finalize_order_pricing 函数，在本轮生产 public schema 检查中均不存在；生产迁移历史也没有该迁移版本。当前生产订单仍为 estimate_only，尚不能证明税费、跨境运费及最终金额计算已经接通。该迁移本身也没有自动配置各国费率，必须由可信运营配置真实税务 / 运费规则后才能 fail-closed 计算。
- **迁移历史仍有来源差异**：生产已有库存预留字段、物流表与 SKU 字段，但候选库存预留迁移 20261214010100 未出现在生产迁移历史；候选 SKU 必选迁移 20261216070000 亦未记录。不能推断具体是手工 SQL 或其他迁移路径造成，也不能直接补写迁移记录或重放迁移。
- 当前建议：暂停真实商品结算 / 支付开放；先核实生产迁移来源并形成经过审查的数据库修复方案，再在隔离环境验证 SKU 必选与报价流程，确认各目标市场税务 / 运费配置后才进入支付沙盒联调。不得直接在生产重放候选迁移。
- 本轮为只读检查；没有生产数据库写入、库存改动、订单创建、支付 / 退款、Edge Function 部署或 PR 合并。Flutter Analyze / Tests / 构建与设备验收仍未完成。

### 2026-12-16：生产商城 Schema Diff 第二轮核验

- 对第一轮结果进一步复核了生产 RPC 的执行 ACL：`checkout_create_orders`、`customer_cancel_checkout_order`、`release_expired_checkout_reservations`、`customer_request_refund`、`create_order_return_request` 均仅授予 `service_role` 执行，`PUBLIC`、`anon`、`authenticated` 均无直接执行权限。相关 SECURITY DEFINER 函数因此仍须经 JWT 验证的 Edge Function / 可信服务端调用，不应开放为客户端 RPC。
- 再次直接检查生产 `checkout_create_orders` 函数定义：当前定义不含 `VARIANT_REQUIRED` 分支；无 `variant_id` 时仍会直接走产品基础库存扣减分支。候选迁移 `20261216070000_require_sku_for_variant_products.sql` 则增加了“商品存在任意 SKU 时必须指定有效 SKU”的保护，但该迁移版本不在生产 migration history。**生产 SKU 必选规则仍未生效，真实结算必须继续阻断。**
- 直接检查生产 public schema，候选报价迁移涉及的 `commerce_currency_metadata`、`commerce_tax_rules`、`commerce_shipping_rates`、`commerce_product_tax_categories`、`order_pricing_quotes` 五张表均不存在；`finalize_order_pricing` 函数也不存在。候选迁移 `20261214020300_order_pricing_engine.sql` 未出现在生产迁移历史。生产订单目前仍处于 `estimate_only`，税费 / 运费报价不可视为已上线。
- 生产当前 products authenticated SELECT policy 仍是“在售商品或卖家自己的商品”；候选迁移 `20261216110000_allow_cart_owners_to_read_unavailable_products.sql` 尚未进入生产 migration history。购物车下架商品可见性修复目前仅在候选分支，生产买家可能仍遇到关联商品因 RLS 隐藏而导致购物车行不显示的问题。
- 生产迁移历史存在 2026-12-13 至 12-16 的已登记记录，但未登记候选版本 `20261214010100`、`20261214020300`、`20261216070000`、`20261216110000`。库存预留字段、物流表等结构又确实已存在；这属于迁移追踪与实际 schema 的来源差异，不能据此推断是手工 SQL，也不能补写历史或重放迁移。
- 当前保护结论：不开放真实支付 / 订单结算；先由隔离环境验证候选迁移，再形成生产 schema diff 与可回滚变更计划。不得直接对生产执行候选迁移。
- 本轮所有数据库查询均为只读；未写入订单、库存、支付或退款数据，未部署 Edge Function，未修改生产 RLS。PR #24 仍 Draft、未合并，GitHub 当前报告 mergeable=false；Flutter Analyze / Tests / 构建与设备验收仍未完成。


## 订单报价过期状态校验修复（2026-12-16）

- 对候选迁移 `20261214020300_order_pricing_engine.sql`、结算 Edge Function 与结算页进行静态联查。
- 发现 `finalize_order_pricing` 原先会在检查订单状态和库存预留有效期之前，直接返回已 finalized 的历史报价。若订单报价生成后库存预留到期并被定时任务取消，后续请求仍可能拿到旧报价。
- 已调整候选 SQL：先确认订单仍为 `pending_payment` 且库存预留未释放、未过期，再允许复用已 finalized 报价。支付意图函数仍独立检查订单状态、报价状态和库存预留有效期。
- 修改文件：`supabase/migrations/20261214020300_order_pricing_engine.sql`。
- 修复提交：`5047c7d877f585fdbebede33e7995cdb9e7dc777`；已重新读取文件并确认新校验位于历史报价复用分支之前。
- 另记录待上线前处理事项：报价引擎当前按商品税类汇总税额，折扣税基和不同司法辖区 / 卖家税务责任仍需明确规则；币种最小单位的舍入策略也需由财务 / 税务规则确认，不能仅凭代码推断。税率与运费规则没有默认数据，缺少配置时应保持失败关闭。
- 本次仅修改候选分支 SQL 文件，没有应用迁移、没有执行生产 SQL、没有创建订单或支付意图。隔离数据库验证、Flutter Analyze / Tests / build 和设备验收仍未完成。


## 支付意图与 Webhook 候选代码静态复核（2026-12-16）

- 复核候选 `payment-intent-create` Edge Function：先用 Publishable Key + 用户 Bearer Token 调用 Auth `getUser` 验证身份，再以服务端密钥调用 service_role-only RPC；响应明确标记 `payment_ready: false`，不会声称已授权或扣款。
- 复核候选 `order-finalize-pricing` Edge Function：同样验证用户身份，并将验证得到的用户 ID 传给 service_role-only 报价 RPC；不接受客户端自行指定 customer_id。
- 复核候选 Airwallex Webhook：包含原始请求体 HMAC-SHA256 验签、时间偏差限制、常量时间签名比较、请求体大小限制、事件 ID 去重、金额 / 币种与本地支付交易核对；事件写入由 service_role-only RPC 执行。以上仅为代码静态检查，尚未使用 Airwallex 官方沙盒事件验证签名头格式、事件顺序及真实账户配置。
- 当前候选分支没有可确认已接通的真实支付渠道创建 / 扣款流程；Webhook 需要先有服务端创建的 provider payment transaction 记录才能匹配事件。不得将支付意图记录视为真实支付。
- 待沙盒联调前处理：明确 Webhook 状态机对乱序的 requires_action / processing / failed 事件的转换规则；补齐金额精度、退款与订单状态的端到端测试；验证迟到成功事件的对账 / 人工处理流程。
- 本轮未部署 Edge Function、未写生产支付账本、未执行支付 / 退款；所有结论来自候选代码静态读取。隔离数据库和支付沙盒验证仍未完成。


## 草稿、多媒体上传与作品合集安全复核（2026-12-16）

- 静态审查 `post_drafts` / `post_draft_media`：草稿表按 author_id 限制本人读写；多媒体记录要求 author_id 为当前用户，并验证 draft_id 指向当前用户自己的草稿；对象路径第一段必须是用户 UUID。单媒体旧草稿通过迁移回填到多媒体表。
- 修复单文件草稿上传校验缺口：`create_draft_repository.dart` 原先在多图路径校验了文件大小和扩展名 / MIME，但单文件路径未统一校验。现在复用 `MediaUploadPolicy`，按帖子类型校验扩展名与 MIME，核对真实文件大小与元数据，并限制在 45 MiB。修复提交：`4063e9fde07caa3d083a824cf001f40a6c262dbf`。
- 只读检查生产 Storage：`post-media` bucket 当前为 private，上传 / 更新 / 删除策略均按对象路径第一段匹配 auth.uid()；访客与登录用户读取策略通过 `private.can_read_post_media(name)` 控制。生产 bucket 的 `file_size_limit` 和 `allowed_mime_types` 当前均为 NULL，因此应用层限制可被绕过，服务端尚未强制大小 / MIME。
- 已在候选迁移 `20261216090000_add_multi_media_post_drafts.sql` 增加 Storage 服务端配置：45 MiB 上限及与 `MediaUploadPolicy` 一致的 JPEG / PNG / WebP / HEIC / MP4 / MOV / M4V / WebM / MKV MIME 白名单；若目标 bucket 不存在则迁移失败关闭。候选提交：`7ff20b0a520b54648b4efa8cb3e5bbfdc7816819`。未应用到生产。
- 作品合集迁移复核：合集及条目读取同时检查合集本身和每个条目的可见性；写入通过校验当前用户拥有条目、类型、数量（1-50）、封面归属及可见性规则的 SECURITY DEFINER RPC。将该 RPC 的 search_path 收紧为空，避免依赖可写 schema 的对象解析。候选提交：`7b04115cb86229ae8eb0a40b80dc662dfe0251d5`。
- 当前仍需隔离环境验证：Storage bucket 配置迁移兼容性、旧对象 MIME / 大小、视频上传及 signed URL、RLS 对 anon / authenticated / owner / non-owner 的行为、合集创建编辑和删除级联。生产 bucket 当前未更改。
- 本轮生产数据库仅执行只读 SELECT；未修改 Storage bucket、RLS、表或函数，未上传 / 删除对象。Flutter Analyze / Tests / build 和设备验收未执行。


## 个人主页、私密作品与媒体访问复核（2026-12-16）

- 生产 RLS 只读核查：`posts` 对 anon 仅开放 public；authenticated 可读 public、本人所有作品及关注作者的 followers 内容。本人 private 内容由 author_id 条件允许本人读取。
- `post_likes` 读取受关联帖子可见性限制；`bookmarks` 仅允许本人读取 / 删除，插入时还检查目标帖子对当前用户可见。点赞 / 收藏列表不会通过关联查询绕过 posts RLS。
- `post_media` anon 仅可读 public 帖子媒体；authenticated 仅可读本人、public 或关注作者的 followers 媒体。Storage `post-media` bucket 为 private；Storage SELECT 策略委托给 `private.can_read_post_media`。该函数为 SECURITY DEFINER 且固定空 search_path，执行权限按 Storage 读策略需要授予 anon / authenticated。
- 生产 profiles 表当前仅有 id、username、display_name、avatar_url、bio、created_at、updated_at 等资料字段。当前 guest / authenticated SELECT policy 为 true，但在已检查的 schema 中未发现邮箱、密码或认证凭据字段；这属于公开资料表，不等于用户认证数据可读。
- 当前生产 posts 表统计结果为 private 帖子 0 条，因此不能用生产样本验证私密媒体 URL、私密作品缩略图或跨账号行为；结论只代表 RLS 定义与当前数据计数。
- 修复个人资料编辑账号切换竞态：编辑时捕获 initiating user ID；对话框返回后再次核对当前用户；Repository 更新必须传入 expectedUserId，并在 SQL UPDATE 中同时按该 ID 过滤及检查返回行，避免把旧账号编辑内容写入切换后的账号。提交：`5aed78ba1f40dccf6197ea9f4fc3ea5650e6b418`（Repository）及 `332284db5c21bebb7e833a3f8eba61d3d0ef8c28`（Screen）。
- 发现 Storage helper `private.can_read_post_media` 原先只匹配 `posts.media_url` 和 `post_media.object_path`，不匹配独立缩略图路径 `posts.thumbnail_url` / `post_media.thumbnail_path`。对于存储在 private bucket 的独立私密视频缩略图，可能导致合法 signed URL 读取失败。已在候选迁移 `20261216090000_add_multi_media_post_drafts.sql` 扩展匹配，并保留作者 / public / followers 三种可见性判断、SECURITY DEFINER 和空 search_path。提交：`37df6f6ecca04c929cc6482201ddd215858bcf36`。未应用生产。
- 仍需隔离环境验证：不同身份对 public / followers / private 主媒体和缩略图的 signed URL；账号 A 打开编辑窗口后切换账号 B 再保存；likes / bookmarks 的跨账号查询；资料表公开字段范围。生产无 private 帖子样本，无法进行端到端验证。
- 本轮生产数据库只执行只读查询，未改 RLS / Storage / 函数或数据。未部署、未创建测试用户。Flutter Analyze / Tests / build 未执行。


## 详情页与会话账号切换隔离复核（2026-12-16）

- 发现作品详情页在账号切换或退出登录后，只重置点赞 / 收藏状态，没有清空已加载的作品正文、图片和视频控制器。若账号 A 正在查看私密作品后切换到账号 B / 游客，旧内容可能继续留在当前页面。已修复：监听用户 ID 变化，立即清空作品数据和视频控制器，递增加载代次，并在新身份下重新请求作品；旧请求和旧视频初始化结果不能覆盖新身份页面。提交：`0d8fdb88736b20fa384f5841644860e34e2730ba`。
- 评论弹层原先不监听身份变化，账号切换时可能继续显示之前身份加载的评论。现改为检测用户 ID 变化并关闭评论弹层。提交：`13baa785125feed2199633a0414a092a3cc52a19`。
- 合集详情页原先不监听身份变化，可能在切换账号后继续显示之前读取的私密合集和成员作品。现监听用户 ID 变化并重新执行合集、成员、媒体查询；加载期间不继续展示旧快照。提交：`ad9f85988e31f07f4c23b6c1f2c51723988063a9`。
- 消息列表、通知列表、会话详情此前已有 active user ID / generation 检查和账号变化时清空状态；本轮回读确认通知加载、已读操作和会话加载均在异步返回后校验当前身份。Repository 对通知已读更新也同时按 notification ID 和 recipient_id 限定。
- 媒体 signed URL 当前使用 3600 秒有效期。签名 URL 在有效期内属于可转发的 bearer URL，退出登录不会主动撤销已签发链接；页面状态清空可阻止应用继续展示旧内容，但不能使已复制的 URL 立即失效。后续需考虑更短有效期与长视频播放续签策略，不能简单缩短而造成播放中断。
- 生产数据与 RLS 核查仍不能代替两个真实账号的设备验收；没有创建测试账号或生成私密帖子。Flutter Analyze / Tests / build 未执行，本轮所有修复仍只在候选分支。


## 合集编辑器账号切换隔离复核（2026-12-16）

- 发现合集创建 / 编辑页在账号切换时没有清空旧账号已加载的作品列表、选择项和封面选择；异步加载也没有身份代次保护。虽然合集保存 RPC 会在服务端校验当前用户对作品的所有权，但编辑器仍可能短暂展示旧账号内容，并允许旧请求覆盖新账号界面。
- 已修复：编辑器监听 AuthService 用户 ID 变化；切换身份时清空标题、描述、已选作品、封面和列表，恢复默认编辑状态并重新加载；每次加载带 generation 与 initiating user ID 检查，旧身份异步结果不能写回；保存返回后仅在发起账号仍为当前账号时关闭页面。候选提交：`f1c76a646392f3b7b82537a5e73dc16f65bf64e2`。
- 本次为客户端状态隔离修复，不替代服务端 RPC 所有权校验。尚未运行 Flutter Analyze / Tests / build，也未做双账号设备验收；没有执行生产数据库写入或部署。


## 草稿仓库账号切换竞态复核（2026-12-16）

- 发现草稿 Repository 的方法在开始时捕获 author_id，但跨越文件读取、Storage 上传、草稿 / 多媒体记录读写等 await 后，没有持续确认当前登录身份。若上传过程中切换账号，后续请求会使用新会话，虽有 RLS 作为最终边界，但可能导致操作失败、清理无法完成或留下旧账号目录中的孤立媒体对象。
- 已增加统一的用户身份一致性检查：草稿列表查询返回后验证身份；媒体文件读取和上传后验证身份；草稿、多媒体记录查询 / 插入 / 更新后验证身份；删除及发布后清理在关键数据库步骤后验证身份。异常清理仅在原账号仍为当前身份时尝试，避免在新账号会话下继续清理旧账号资源。候选提交：`9df9cc0317c21469aa0e946a226b3b51c1da4988`。
- 该修复不能取消已经发出的网络请求；若身份在上传成功后改变，且新会话无法访问旧账号 Storage 对象，仍可能产生需要后续清理的孤立对象。需在隔离环境 / 双账号设备测试验证，并考虑后续提供服务端孤立对象回收机制。
- 本轮只修改候选分支代码与文档；没有执行生产数据写入、Storage 删除、迁移或部署。Flutter Analyze / Tests / build 尚未运行。


## 媒体缓存、签名 URL 与中英文界面复核（2026-12-16）

- 静态检查 FeedRepository、ProfileRepository、PostCollectionRepository 与作品详情页：私有 `post-media` 对象由客户端按需创建 signed URL，当前多个读取路径使用 3600 秒有效期。signed URL 本身是有效期内可转发的 bearer URL，退出登录不会即时撤销已签发链接；页面账号切换清空状态并重新按新身份查询，但不能撤销已复制的 URL。
- 在本轮检查的这些 Repository 中未发现将私有媒体 URL 写入持久化本地数据库 / 文件缓存的实现；Flutter 网络图片与视频播放器仍可能在进程内保留资源或缓存，不能据此声称退出登录后所有内存缓存立即清空。当前没有统一的媒体 URL 续签 / 过期重试层；超过一小时后，图片或视频继续使用旧 URL 可能读取失败。后续应设计短 TTL、播放期间续签和过期重试，并处理播放器切换时的资源释放。
- 国际化结构：应用目前只声明简体中文 `zh` 与英语 `en`，`AppStrings` 是手写 getter 字典，并非 ARB / 代码生成体系。首页主频道、底部导航等核心词有双语映射；首页内容分类目前通过两组内联列表分别提供中英文；若干页面也在 Widget 内直接写双语三元表达式。当前检查到的首页分类有中英文版本，未据此判定为缺失翻译，但这种分散方式增加后续扩展语言和一致性维护成本。
- 本轮只做静态读取与问题记录，没有改动缓存策略、签名 URL 时长、语言设置或生产配置。尚未进行设备内存缓存、URL 到期、弱网重试、中文 / 英文全页面走查。未来增加语言前建议先统一字符串资源结构，并建立遗漏键检查。


## 商城交易链路第二轮只读审查（2026-12-16）

- 本轮对生产 Supabase 的商品、SKU、购物车、订单、订单行、物流、售后、支付交易、退款和收货地址表执行只读核验：上述 10 张生产表均已启用 RLS。生产策略确认游客可读取在售商品和有效 SKU；登录用户可读取自己的购物车、地址、订单、支付记录与退款记录；卖家订单数据通过 JWT 验证的 Edge Function 按 seller_id 过滤。
- 购物车生产索引包含 `cart_items_unique_selection(user_id, product_id, coalesce(variant_id, zero_uuid))`，可防止同一用户对同一商品 / SKU 并发添加出重复行。库存结算 RPC 对购物车、商品及 SKU 加锁后扣减库存；订单创建使用客户范围幂等键，并生成 20 分钟库存预留。生产 cron 已启用，每分钟调用 `release_expired_checkout_reservations()` 释放超时库存。
- 售后生产结构具备每个订单商品行一个未关闭申请的唯一索引；`create_order_return_request` 锁定订单行和订单，并按已申请数量校验剩余可退数量。该 RPC 为 SECURITY INVOKER，执行权限仅授予 service_role，由 JWT 验证的 `order-after-sales` Edge Function 调用。当前售后 Edge Function 仅实现买家列表、卖家列表、创建申请和卖家接受 / 拒绝；接受申请后的退货收货、退款批准、退款完成与售后状态闭环尚未形成完整的端到端操作流程。单独的退款接口当前明确返回 `provider_refund_started: false`，不能视为已发起支付渠道退款。
- **发现生产卖家订单状态更新存在未检查错误**：生产 `seller-orders` Edge Function v2 在卖家标记备货时，先 upsert 物流记录，再尝试将订单从 paid 改为 processing，但没有检查第二次 UPDATE 的错误，可能出现接口返回成功而订单状态未更新。候选分支的 `supabase/functions/seller-orders/index.ts` 已检查该错误并在失败时返回 `ORDER_STATUS_UPDATE_FAILED`；但生产当前仍是 v2，候选修复尚未部署。不得把候选修复描述为生产已生效。
- 生产 Edge Function 状态核验：`checkout-create-order` v1、`order-after-sales` v4、`seller-orders` v2、`checkout-cancel-order` v1、`customer-request-refund` v2 均为 ACTIVE 且 `verify_jwt=true`。Edge Function 的 JWT 验证与代码内 Auth getUser 校验均应保留，service_role 不得进入客户端。
- **购物车下架商品可见性仍未修复到生产**：生产 products authenticated SELECT policy 仍仅允许在售商品或卖家自己的商品；候选迁移 `20261216110000_allow_cart_owners_to_read_unavailable_products.sql` 未进入生产迁移历史。买家购物车通过 products inner join 读取商品信息时，下架商品可能因 RLS 被隐藏，导致购物车行不显示；候选修复仍需隔离验证。
- **全球交易模型仍不足以直接支持正式全球结算**：候选报价引擎按币种最小单位、收货国家 / 地区 / 邮编、商品税类和卖家运费规则进行 fail-closed 报价；但生产缺少其五张配置 / 报价表及 `finalize_order_pricing` 函数，且候选迁移未应用。候选运费算法目前是卖家级基础费用 + 按件费用 / 免运门槛，税费按商品税类选取单条有效税率；全球上线前仍需明确 VAT / GST / 销售税的多级税规则、含税 / 未税定价、折扣税基、卖家税务责任、跨境关税、重量 / 尺寸 / 物流方式及受限商品地区规则，不能把当前候选算法视为已覆盖全部国家和地区。
- 本次生产业务表行数核验均为 0（products、product_variants、cart_items、orders、order_items、order_shipments、order_return_requests、payment_transactions、refund_records）。因此目前没有真实生产商品、订单或售后样本可做端到端验收；空表结果不能证明实际交易链路工作正常。
- Supabase 安全 Advisor 另提示 Auth 泄露密码保护未启用；`moderation_review_queue` 启用了 RLS 但没有客户端策略，当前表现为客户端不可访问。后者可能是仅供服务端审核队列的有意设计，仍需确认运营后台访问路径；前者应纳入上线前安全配置检查。
- 生产 `checkout_create_orders` 与 `release_expired_checkout_reservations` 是 SECURITY DEFINER，执行权限仅授予 service_role；当前函数配置的 search_path 为 `public, pg_temp`。虽然当前调用边界受服务端权限控制，仍建议在后续候选迁移中进一步收紧为固定空 search_path，并确保对象引用显式限定 schema。
- 本轮仅执行生产只读 SQL、读取 Edge Function 元数据 / 代码及候选分支静态文件；没有生产数据库写入、库存改动、订单创建、退款、支付、Edge Function 部署或 PR 合并。Flutter Analyze / Tests / build、隔离数据库测试及真实设备 / 双账号验收仍未完成。

## 商城交易链路只读审计（2026-12-16）

### 生产 Supabase 现状（只读核验）

- 生产数据库存在商品目录、规格、购物车、订单、订单行、物流、售后、支付交易和退款记录结构；相关业务表均启用 RLS。
- 当前生产数据量：商品分类 8 条；商品、SKU、购物车、订单、订单行、支付交易和退款记录均为 0 条。当前没有真实商品或订单样本可用于端到端验收。
- 生产环境不存在 `commerce_currency_metadata`、`commerce_product_tax_categories`、`commerce_shipping_rates`、`commerce_tax_rules`、`order_pricing_quotes`；生产数据库也没有 `finalize_order_pricing`、`create_payment_intent` 等对应函数。
- 生产订单 `pricing_status` 默认仍为 `estimate_only`。因此订单金额目前不能被视为已完成税费、运费和最终结算核价。

### 代码与部署差异

- 生产 `checkout-create-order` Edge Function v1 为 ACTIVE 且启用 JWT 验证；当前生产 `checkout_create_orders` RPC 尚未包含候选迁移中的 `VARIANT_REQUIRED` 校验。候选分支已包含 `20261216070000_require_sku_for_variant_products.sql`，但该迁移未应用到生产。上线前必须先在隔离环境验证，再按正式迁移流程处理，避免变体商品绕过 SKU 价格 / 库存。
- 候选客户端结账会调用 `order-finalize-pricing`，但生产尚未部署该 Edge Function，生产也没有对应 RPC。客户端会把失败订单保留为估算金额；该行为避免伪装正式报价，但当前不能完成最终结算。
- 候选分支存在定价引擎迁移 `20261214020300_order_pricing_engine.sql`，生产迁移历史和实际结构均未包含其配置表与报价表。迁移尚未经过独立 Supabase 环境验证，不能直接应用到生产。
- 生产没有部署 `payment-intent-create`、`airwallex-webhook`；数据库没有对应的支付意图创建 / 已验证支付事件入账函数。当前不存在可完成授权、扣款、支付确认的生产支付闭环。
- 生产 `customer-request-refund` v2 为 ACTIVE 且启用 JWT 验证；退款 RPC 仅授予 service_role。Edge Function 明确返回 `provider_refund_started: false`，因此它只是受控退款申请记录，不会向支付服务商发起真实退款。
- 生产 `seller-orders` v2 与 `order-after-sales` v4 为 ACTIVE 且启用 JWT 验证；卖家订单 / 发货和售后流程仍需测试多卖家订单、部分发货、重复请求及状态失败补偿。

### 全球商城能力缺口

- 候选定价引擎目前是基础规则框架：按订单币种精度、卖家目的地运费规则、商品税类和地区税规则计算报价。
- 全球正式上线还需覆盖可叠加税种、含税 / 未税定价、VAT / GST 注册地与申报责任、进口关税和清关、商品受限地区、数字商品税、税务豁免、配送服务等级及退货跨境成本等规则；不能仅凭当前基础表宣称全球税务合规。
- 生产尚无币种精度、税率或运费配置；未配置规则时应继续 fail closed，不得回退为默认 0 税 / 0 运费并开放付款。

### 本轮结论

- 商城目录和购物车代码已存在，生产目录目前只有 8 个分类，没有商品数据。
- 订单、库存预留、订单行快照、卖家发货、售后申请和退款申请已有基础结构或服务端入口，但尚无生产业务样本验证。
- **真实支付、最终税费 / 运费报价、退款执行均未就绪。商城与支付仍属于第一阶段目标，但不能标记为已上线。**
- 本轮只读检查生产 Supabase；未修改生产数据库、RLS、Storage、Edge Function 或真实交易数据。
- 未创建收费 Supabase 分支；Flutter Analyze / Tests / Build 和设备验收仍未执行。

## 游客浏览与认证边界复核（2026-12-16）

### 路由与页面代码检查

- `app_router.dart` 使用五个 StatefulShell 分支：Home、Shorts、Create、Messages、Profile；全局 redirect 仅处理密码恢复流程，没有全局 AuthGate。
- 登录 / 注册通过可关闭 AuthDialog 呈现；`requireSignIn` 对游客显示弹窗，关闭后返回 false，不应阻断主页面导航。
- Home / Shorts 的公开内容读取保持游客可用；点赞、评论、收藏、关注等操作在交互入口要求登录。
- Create 页面可作为主导航页面打开，但保存草稿、发布等账号动作要求登录。
- Messages 页面游客可进入，但私信与通知数据区域提示登录，不向游客暴露会话数据。
- Profile 页面游客可打开并浏览访客态；编辑资料、账号数据分类和订单等账号操作要求登录。退出登录入口只在已登录状态显示。
- AuthService 通过 Supabase Auth 状态流通知页面；Home、Shorts、Messages、Profile 等相关页面按当前用户身份刷新或清理状态。此前已完成的消息 / 详情 / 合集账号切换竞态修复继续保留。

### 生产 RLS 只读核验

- `posts`：anon 仅可读取 public；authenticated 可读取 public、本人及关注作者的 followers 内容。
- `comments`：anon 仅可读取 public 帖子评论；authenticated 读取范围受帖子可见性限制，新增评论必须以当前用户身份写入。
- `post_likes` / `bookmarks`：读写仅授予 authenticated；写入和删除受当前用户 ID 与目标帖子可见性约束。
- `follows`：读取仅授予 authenticated；新增关注必须满足 follower_id = auth.uid()，取消关注仅能删除自己的关系。
- `conversations` / `conversation_members` / `messages`：读取要求 authenticated 且为会话成员；消息写入要求 sender_id = auth.uid() 且属于该会话。
- `notifications`：仅收件人可读取和更新自己的通知。
- `profiles`：anon / authenticated 可读取公开资料字段；用户只能插入或更新自己的 profile 行。当前 profiles 表只包含公开资料字段，不含认证凭据。

### 本轮结论与待验收

- 代码路由和生产 RLS 与“游客浏览五个主页面、账户操作才要求登录”的产品决定基本一致；没有发现全局登录拦截。
- 这是静态代码审查与生产策略只读核验，不代表已经完成游客 / 登录 / 退出 / 双账号真机验收。
- 邮箱验证回跳、密码恢复深链、登录弹窗关闭、游客连续浏览五个页面、账号切换时所有页面状态清理，仍需设备验收。
- 本轮未修改生产数据库、RLS、Auth 配置或 Edge Function；Flutter Analyze / Tests / Build 未执行。

## 库存、发货与售后并发审计（2026-12-16）

### 结账与库存预留

- 候选迁移 `20261216070000_require_sku_for_variant_products.sql` 中的 `checkout_create_orders` 使用客户 + 幂等键 advisory transaction lock，重复请求返回原订单；锁定购物车行、父商品行及选中 SKU 行后再读取价格和库存并扣减。
- 变体商品必须提供有效 SKU；无变体商品使用商品库存；SKU 价格优先于商品基础价格。库存扣减、订单行快照和购物车删除处于同一个数据库函数事务内，发生异常时会整体回滚。
- 候选迁移未应用到生产。生产 checkout RPC 仍是旧定义，缺少 `VARIANT_REQUIRED` 防护，不能把候选库存安全性视为生产现状。
- 生产迁移历史与实际 schema 不一致：订单预留、物流、售后和支付结构有部分存在，但对应候选迁移版本没有完整记录。禁止直接重放整组历史迁移；必须先形成经过审查的增量迁移并在隔离环境验证。

### 售后退货数量累计缺口

- 生产 `create_order_return_request` 当前只检查本次申请数量不超过订单商品购买数量，没有累计该商品此前已申请、已接受、已退款或已关闭的退货数量。
- 生产唯一索引 `order_return_requests_one_open_per_item_idx` 只限制同一订单商品同时存在一个未结束申请；被拒绝、退款或关闭后可以再次申请。因此旧 RPC 存在累计退货数量超过购买数量的风险。
- 候选分支已有迁移 `20261214010500_after_sales_remaining_quantity_guard.sql`：锁定订单商品与订单行，累计此前所有非 seller_rejected / rejected / cancelled 状态的请求数量，再检查剩余可退数量；并发请求会串行消费剩余数量。
- 生产迁移记录仅到 `20261214002707`，没有对应的剩余数量保护迁移版本；候选修复尚未进入生产。
- Edge Function 已将 `RETURN_QUANTITY_EXCEEDS_REMAINING_PURCHASE` 映射为业务错误，但生产 RPC 当前不会触发该错误，进一步说明候选与生产定义不一致。

### 多卖家发货状态竞争

- 候选 `seller-orders` 先查询订单 / 当前物流状态，再分别 upsert `order_shipments`，之后再次查询全部卖家发货状态并更新父订单。每个请求内有错误检查，但整个多步骤流程不是一个数据库原子事务。
- 同一卖家并发执行 `mark_processing` 与 `mark_shipped`，或发货与订单取消 / 其他状态变更交错时，预检查与写入之间存在竞态窗口；父订单条件更新也未检查实际影响行数，可能出现物流记录已写入但父订单状态未同步的情况。
- 正确修复方向是服务端事务 RPC：锁定订单行，验证订单状态和卖家归属，锁定对应物流行，执行合法状态迁移，再基于所有卖家物流状态更新父订单；返回实际状态和幂等结果。仅增加客户端重试或前置查询不能消除竞态。
- 当前没有安全隔离的 Supabase 开发分支，且生产迁移历史有漂移。本轮不直接改生产，也不在未经本地 / 隔离环境验证的情况下追加并部署交易状态机 RPC。

### 退款并发与真实执行

- 生产 `customer_request_refund` RPC 锁定订单和支付交易，并按支付交易汇总 requested / approved / processing / succeeded 的退款金额，校验剩余可退金额；退款幂等键唯一，基本的金额超额并发保护已存在。
- 该 RPC 只建立退款申请记录，生产 Edge Function 返回 `provider_refund_started: false`；真实支付渠道退款、服务商异步结果、失败重试和对账尚未形成闭环。
- 本轮未执行真实支付、退款、库存写入或物流写入。

### 本轮结论

- 候选结账 SQL 已具备较好的库存行锁和幂等保护，但生产仍缺 SKU 必选保护迁移。
- 售后累计退货数量保护已在候选分支，生产尚未应用；这是应优先解决的交易完整性阻断项。
- 多卖家发货仍有跨步骤竞态，需要原子数据库状态迁移，不应以客户端补丁掩盖。
- 本轮仅执行代码审查与生产元数据 / 函数定义只读核验；未更改生产数据库、Edge Function、商品库存、订单或退款数据。
- 未创建收费 Supabase 分支；Flutter Analyze / Tests / Build 与并发集成测试仍未执行。


## 商品编辑、SKU 与购物车一致性审计（2026-12-16）

### 商品价格与历史订单快照

- 候选客户端购物车读取当前 products / product_variants 价格；结账 RPC 不接受客户端提交的成交单价，而是在数据库锁定商品 / SKU 后读取当前价格，并将名称、规格、SKU、数量、单价和行金额写入 order_items 快照。因此卖家在买家结账前调整价格，会影响购物车当前展示和新订单价格；已创建订单的历史订单行不会因后续商品改价而自动改变。
- 商品币种按当前商品记录分组创建订单；商品币种在结账锁定后再次核对，避免读取后币种发生变化造成跨币种混单。
- 该路径属于代码与函数定义静态核验。生产目前没有商品、SKU、购物车或订单样本，未能进行真实价格变更 / 下单回归测试。

### 库存字段语义与编辑

- 卖家 SKU 编辑界面明确将库存字段标注为“可售库存（不含已预留订单）”，并说明待付款订单会扣减可售库存，取消或超时后返还数量。候选结账函数正是从 product_variants.stock_quantity 扣减，取消 / 超时函数再加回；按当前界面定义，该字段代表可售量，不是包含预留量的仓库实物总量。卖家编辑时必须继续明确这一语义，不能把实物总库存误填到可售库存字段。
- 无规格商品的商品编辑界面目前标注“基础库存（无规格商品使用）”，没有像 SKU 编辑界面一样明确说明其与待付款预留的关系。建议统一中英文提示，明确填写的是当前可售数量，避免卖家把预留中的数量重复计入。
- 商品和 SKU 的价格、库存、启停状态由卖家直接更新对应行；库存字段有非负约束，SKU 的价格可为空并回退到商品价格。当前没有独立的库存流水 / 实物库存与预留库存双字段模型，因此后台运营盘点、库存调整审计和对账能力仍不足。后续若需要按仓库实物量管理，应引入库存流水或 on_hand / reserved / available 分层模型，而不是改变现有字段含义。

### 下架商品与购物车读取

- 生产 products 的 authenticated SELECT policy 目前只允许读取在售商品或卖家自己的商品。购物车客户端通过 products inner join 读取商品；当卖家下架商品后，买家虽然仍拥有 cart_items 行，但商品行会被 RLS 隐藏，inner join 可能使购物车项目无法显示，也就无法从界面正常移除。
- 候选迁移 `20261216110000_allow_cart_owners_to_read_unavailable_products.sql` 为 products 增加“当前用户自己的购物车商品可读”条件，能解决父商品被隐藏的问题；该迁移未应用生产，必须先隔离验证。
- 已补充候选迁移：product_variants 的 authenticated SELECT policy 允许购物车所有者读取自己 cart_items 所引用的 SKU，即使商品已下架或该 SKU 已停用；其他买家仍不能读取非公开 SKU。该策略通过 cart_items 的 owner-scoped SELECT 关系判断，不读取其他用户购物车。迁移仍未应用生产，必须在隔离环境验证 RLS 递归 / 查询行为后再考虑上线。

### SKU 删除与订单历史

- cart_items.variant_id 外键对 SKU 使用 ON DELETE CASCADE，因此卖家删除尚未进入订单行的 SKU 时，引用该 SKU 的购物车行也会被级联删除；当前界面没有向买家展示“规格已删除”的保留提示。
- order_items.variant_id 外键使用 ON DELETE RESTRICT，已进入订单行的 SKU 不可直接删除，能保护历史订单关联；order_items.product_id 使用 ON DELETE SET NULL，商品删除后仍保留订单行的商品名称 / 规格 / SKU / 成交价快照。
- 生产数据库当前没有商品和订单数据，以上外键行为来自生产约束定义核验，尚无实际业务样本验证。

### 本轮结论与处理优先级

- **生产优先阻断项：** 生产 checkout RPC 缺少候选迁移中的 `VARIANT_REQUIRED` 检查；当前生产购物车 INSERT policy 允许 variant_id 为空且只检查商品基础库存，即使该商品已经配置 SKU，也可能绕过 SKU 价格和 SKU 库存。候选修复未应用生产，商城正式开放结账前必须在隔离环境验证并按迁移流程修复。
- **生产购物车体验缺陷：** 下架商品可能因 products RLS + inner join 从买家购物车消失。候选 products 可见性迁移尚未应用；SKU 的购物车所有者读取策略也需要补充验证。
- **库存语义：** SKU 库存编辑已明确为可售库存（不含预留），现有扣减 / 返还逻辑与该语义一致；无规格商品提示需补齐。当前没有库存流水，不适合支持复杂仓库盘点与审计。
- 本轮只读检查候选客户端 / SQL、生产 RLS、外键与函数定义；没有修改生产数据库、商品、SKU、购物车、订单或库存，没有部署 Edge Function，也没有执行真实结账。
- 未创建收费 Supabase 分支。由于没有隔离数据库和生产样本，本轮不能声称并发库存、下架后购物车、SKU 删除或价格变更流程已通过集成测试；Flutter Analyze / Tests / Build 与设备验收仍未执行。


### 本轮候选修正与 CI 状态（2026-12-16）

- 候选分支已将无规格商品库存字段改为“可售库存（不含已预留订单）”，并补充中英文说明，明确待付款预留在取消 / 超时后返还，避免卖家把仓库实物总量误填为可售量。
- 候选迁移 `20261216110000_allow_cart_owners_to_read_unavailable_products.sql` 已扩展 product_variants SELECT policy：购物车所有者可读取自己购物车引用的 SKU，即使商品已下架或 SKU 已停用；其他用户仍不能读取非公开 SKU。此迁移只更新候选代码，未应用生产，尚未经过隔离环境 RLS 测试。
- 上述代码和文档变更已推送 PR #24。最新候选 head：`9e64cd3f300d4d0ac7229a6f941e4829efa35913`。
- 最新 push Actions run #842（`49771259312`）中，`validate` 与独立 runner probe 均失败，GitHub jobs API 返回两者 steps 为空；Android emulator smoke test 与 iOS simulator build 均 skipped。该运行没有提供 Flutter Analyze / Tests / Build 的结果，不能归因为源码失败，也不能视为通过。
- PR #24 仍为 Draft、未合并，GitHub 当前报告 `mergeable=false`。未执行合并、生产迁移或部署。


## 订单取消、预留释放与退款闭环审计（2026-12-16）

### 取消订单与库存返还

- 生产数据库 `customer_cancel_checkout_order` 会先锁定订单行（`FOR UPDATE`），仅对 `pending_payment` 且尚未释放预留的订单返还库存，再在同一数据库事务内将订单标记为 `cancelled` 并写入 `reservation_released_at`。重复取消、已付款或已释放订单不会再次返还。
- 生产 `release_expired_checkout_reservations()` 同样锁定待付款订单，使用 `FOR UPDATE SKIP LOCKED` 避免多个 worker 重复处理；返还商品 / SKU 库存后标记订单取消。生产 pg_cron 中已存在启用的每分钟任务调用该函数。
- 这两条库存返还路径的订单状态和库存更新位于同一 PostgreSQL 函数事务中；按函数定义，若中途 SQL 失败会整体回滚。这里只读审阅了函数定义和 cron 元数据，没有执行真实订单或并发测试。
- 卖家端没有硬删除商品入口，商品采用 active / archived / draft 状态切换；因此本轮没有发现卖家从当前 UI 删除基础商品而导致待付款无规格订单的 product_id 被外键 SET NULL、后续无法返还基础库存的直接操作路径。数据库层仍保留该外键语义，未来若增加硬删除功能，必须禁止删除存在未释放库存预留的商品。

### 付款事件与超时竞态

- 候选 Airwallex webhook 的数据库函数先锁定 payment transaction，再锁定 order。成功事件只有在订单仍为 pending_payment、价格已 finalized、库存预留未释放且未过期、金额和币种完全匹配时才把订单置为 paid；否则把订单置为 disputed，避免迟到的支付成功事件把已取消 / 已释放库存的订单伪装成正常付款成功。
- 候选 webhook 对同一 provider event ID 做幂等记录，并校验支付金额、币种；失败 / 取消事件不会把已成功付款降级。候选 Payment Intent 创建函数只记录服务端意图，Edge Function 明确返回 `payment_ready: false`，并未接入真实支付授权或扣款。
- **生产与候选的差异：** 生产当前没有 `payment-intent-create` 或 `airwallex-webhook` Edge Function；生产仍没有真实支付通道闭环。上述迟到支付保护仅存在候选迁移 / 代码，未部署生产，也未通过支付沙盒事件验证。

### 退款与退货流程断点

- 生产 `customer_request_refund` 会锁定订单和支付交易、校验已验证支付、币种和剩余可退款金额，并通过幂等键防止重复请求；但生产 Edge Function 返回 `provider_refund_started: false`，仅创建退款申请，不会向支付服务商发起退款。
- 生产 `order-after-sales` 允许卖家将退货 / 售后申请从 submitted 更新为 seller_accepted 或 seller_rejected，并用条件更新避免重复审核；卖家接受申请本身不会调用退款函数、支付服务商退款或库存返还。
- 当前 `refund_records` 没有 `order_return_request_id` / `order_item_id` 关联字段；售后申请和金额退款记录是两套独立记录。当前流程没有“卖家接受退货 → 买家寄回 → 卖家验收 → 按商品行金额创建退款 → 支付渠道确认 → 订单 / 退款状态同步”的完整闭环。
- 实物退货不应在卖家刚接受申请时就自动加回可售库存；应在退货实物收回并验收后，根据商品状态和可再次销售条件执行库存入库，并写入库存流水。数字商品或无需退货的退款则应走不同策略。
- 生产数据库现有 refund_records、order_return_requests 均无业务样本，不能声称真实退款或退货已完成验收。

### 本轮结论与上线门槛

- **已确认可用的基础能力：** 待付款订单取消和每分钟超时释放有数据库事务保护；重复处理不会重复返还库存。生产 cron 任务处于 active。
- **支付上线阻断：** 生产尚无真实 Payment Intent / provider webhook；候选迟到支付保护未部署、未经过 provider sandbox 验证。
- **退款 / 售后上线阻断：** 退款申请没有真实 provider refund；卖家接受售后申请与金额退款、库存验收没有闭环关联。
- 本轮仅检查候选代码、生产 SQL 函数、外键、索引、Edge Function 清单和 cron 元数据；未创建 / 取消订单、未修改库存、未发起退款、未触发 cron、未部署函数或迁移，也未改动生产数据。
- 未创建收费 Supabase 分支。并发、支付 webhook 重放 / 乱序、退款沙盒、退货验收入库测试均未执行；Flutter Analyze / Tests / Build 与设备验收仍未执行。

## 多卖家订单、部分发货与物流状态闭环审计（2026-12-16）

### 生产结构与订单状态

- 生产 `orders.order_status` 允许 `pending_payment / paid / processing / shipped / delivered / cancelled / partially_refunded / refunded / disputed`；生产 `order_shipments.shipment_status` 允许 `preparing / shipped / delivered / exception`。
- 生产 `order_shipments` 对 `(order_id, seller_id)` 有唯一约束，因此当前模型是“每个卖家在同一订单下最多一条物流记录”，不支持同一卖家拆成多个包裹分别跟踪。
- 生产 `order_items` 按 seller_id 归属卖家；买家订单查询嵌套读取订单全部 `order_shipments`，卖家查询只读取当前卖家的物流记录。

### 多卖家与部分发货

- 生产 / 候选 `seller-orders` 在卖家发货后，统计订单涉及的全部 seller_id；只有每个卖家都存在 `shipped` 或 `delivered` 物流记录时，才尝试把父订单从 `paid / processing` 更新为 `shipped`。
- 因此多卖家订单的部分发货会暂时保留父订单 `processing`，各卖家的独立物流状态由 `order_shipments` 表达。买家订单页可显示每条物流记录的承运商、单号和物流状态；这能展示多卖家分批发货，但父订单没有专门的 `partially_shipped` 状态。
- 当前每个卖家仅一条物流记录。一个卖家需要分两个包裹、不同承运商或不同发货批次时，现有唯一约束和界面无法完整表达，需要后续改为 shipment / shipment_items 多包裹模型。
- 卖家列表接口最多读取最近 200 条订单行；订单量超过该上限时，旧订单可能不会出现在卖家订单列表中。上线前应改为稳定分页，避免静默截断。

### 生产 Edge Function 与候选代码差异

- 生产 `seller-orders` 当前为 ACTIVE v2、`verify_jwt=true`。已直接读取生产函数源码，不只是根据候选分支推断。
- 生产函数支持 `list`、`mark_processing`、`mark_shipped`；没有 `mark_delivered`，也没有承运商 webhook / 物流轨迹同步入口。生产订单状态虽然允许 `delivered`，但当前卖家发货函数不会把物流或父订单推进到已送达。
- 生产 `mark_shipped` 会写入承运商、单号、`shipped` 和发货时间，再查询所有卖家的物流状态并聚合父订单。当前没有检查已存在的物流是否已经发货，因此重复调用可能覆盖原承运商 / 单号和发货时间。
- 候选分支比生产 v2 多了发货前读取现有物流并拒绝已 `shipped / delivered` 的检查，也补充了父订单更新错误检查；但候选仍然是多个独立 REST 请求，不是一个数据库事务。候选的前置检查与后续 upsert 之间仍有竞态窗口。
- 生产 v2 的 `mark_processing` 和 `mark_shipped` 在读取父订单状态后分步写物流、再更新父订单；部分父订单更新没有检查实际影响行数。网络失败或并发请求可能造成物流记录与父订单状态短暂或持续不一致。
- 生产和候选均没有买家确认收货 / 自动送达流程，也没有物流服务商事件签名验证、事件去重、乱序处理或轨迹拉取。买家目前只能看到数据库中卖家手动填写的物流信息，页面没有承运商事件驱动的状态刷新闭环。

### 售后与订单状态联动

- 买家订单页在 `paid / processing / shipped / delivered / partially_refunded` 状态下允许按订单商品行申请售后；卖家售后审核仍是独立入口。
- 现有订单状态模型没有“部分发货”或“部分送达”状态；也没有按订单商品行聚合已发货数量 / 已送达数量。因此多卖家、多商品订单发生部分发货或部分送达时，买家只能从各条物流记录理解进度，不能从父订单状态准确看出哪些商品已发出或已送达。
- 退货申请状态包含 `return_in_transit / return_received`，但当前物流表与退货申请没有独立退货包裹记录的闭环关联；不能把正向发货物流状态当作退货物流状态。

### 修复方向与上线门槛

- **优先修复：** 将备货、发货、父订单聚合放入一个服务端 PostgreSQL 事务 RPC：锁定父订单、校验卖家订单行归属与允许的父订单状态、锁定 / 更新当前卖家物流记录、聚合全部卖家状态，并在同一事务内更新父订单；返回实际状态和幂等结果。拒绝重复发货覆盖，检查条件更新的影响行数。
- **补齐送达：** 明确由可信物流 webhook 或买家确认收货触发 `delivered`，定义签名验证、事件幂等、乱序保护和超时自动确认规则；不要让客户端任意把订单标成已送达。
- **补齐部分履约：** 在需要拆包裹的情况下引入一卖家多 shipment 及 shipment_items，按订单商品数量聚合部分发货 / 部分送达；父订单状态必须由数据库统一计算，避免客户端各自推断。
- **补齐售后关联：** 退货包裹使用独立物流记录并关联 return request；退货验收、退款和库存入库仍须分别完成状态校验，不因卖家接受申请或正向物流送达就自动退款 / 加库存。
- 本轮只读取候选代码、生产 Edge Function 源码和生产数据库约束定义；没有调用发货 / 备货接口，没有写订单或物流数据，没有修改生产数据库或部署函数。
- 生产订单 / 物流表没有可用于端到端验收的业务样本；多卖家并发、重复发货、拆包裹、物流 webhook、买家确认收货及售后联动均未做集成测试。未创建收费 Supabase 分支；Flutter Analyze / Tests / Build 与设备验收仍未执行。

## 多卖家发货原子事务候选修复（2026-12-16）

### 本轮候选代码改动

- 新增候选迁移 `supabase/migrations/20261216120000_atomic_seller_order_fulfillment.sql`，定义 `seller_update_order_fulfillment` 服务端 RPC。
- RPC 先锁定父订单行（`orders FOR UPDATE`），再验证当前卖家确实拥有该订单商品行，并只允许父订单处于 `paid / processing`。
- 备货和发货在同一数据库事务内写入 `order_shipments` 并更新父订单状态；发货后重新按订单全部 seller_id 聚合物流状态。只有全部卖家都为 `shipped / delivered` 时，父订单才进入 `shipped`；否则保持 / 转为 `processing`。
- 对已经 `shipped / delivered` 的卖家物流记录拒绝再次发货，避免重复请求覆盖承运商、单号和发货时间。
- RPC 使用 `SECURITY DEFINER` 和固定 `search_path`，撤销 public / anon / authenticated 执行权限，仅授予 `service_role`。Edge Function 先通过 Supabase Auth 验证 JWT，再从验证后的用户身份取得 seller_id，客户端不能自行指定 seller_id。
- 候选 `supabase/functions/seller-orders/index.ts` 的 `mark_processing / mark_shipped` 已改为调用该事务 RPC；列表查询仍保留原来的最多 200 条订单行限制，后续需分页化。
- RPC 对同一父订单行锁形成串行化点，因此两个卖家同时发货时会依次聚合，避免两个请求分别读取旧物流状态后互相覆盖父订单状态。

### 当前边界与验证状态

- 这只是候选分支中的 SQL 迁移和 Edge Function 改动，尚未应用到生产数据库，也没有部署生产 Edge Function。
- 当前数据库模型仍是每个卖家每个订单一条物流记录；本次没有实现同一卖家多包裹、shipment_items、物流 webhook、签收 / 自动送达或退货物流。
- 本轮未执行 SQL 迁移、RPC 调用、真实发货、订单状态写入或并发测试；没有收费 Supabase 分支可供隔离验证。
- 上线前必须在隔离 Supabase 环境验证：卖家越权、订单不存在、未付款订单、重复发货、两个卖家并发发货、备货与发货竞争、数据库写入失败回滚、父订单状态聚合及 RPC 权限。
- Flutter Analyze / Tests / Build 和真机验收仍未执行；GitHub Actions 对本次提交是否启动及结果需另行核实。
- 最新提交 `e973dd6` 对应 GitHub Actions Flutter CI run #849 于 2026-12-16 10:23 UTC 结束失败；`validate` 与 runner probe 均在约 2 秒内结束，jobs `steps=[]`、runner_id=0，iOS / Android jobs 被跳过，artifacts 为 0。现有证据仍指向 Actions job 启动 / runner 分配阶段异常，不能据此判定 Flutter 源码失败，也没有 Analyze / Tests / Build 成功证据。


## 送达签收与售后退款闭环复核（2026-12-16）

### 生产环境只读核验

- 生产 Edge Function `order-after-sales` 为 ACTIVE v4、`verify_jwt=true`。当前支持客户列表、卖家列表、客户创建申请、卖家接受 / 拒绝四类动作；没有退货物流登记、退货签收、验货结果、售后批准退款或关闭申请的服务端动作。
- 卖家审核通过条件更新 `request_status='submitted'` 的记录，重复审核会被拒绝；这一段有条件更新保护。但接受申请只把状态改为 `seller_accepted`，不创建退货运单、不发起退款，也不调整库存。
- 客户端售后页已明确提示“商家已同意申请，退货寄送及实际退款流程尚未开放”，因此当前 UI 没有把接受申请伪装成退款完成。
- 生产 Edge Function `seller-orders` 为 ACTIVE v2、`verify_jwt=true`。目前只有 `list / mark_processing / mark_shipped`；没有 `mark_delivered`。卖家不能通过该函数直接确认送达。
- 买家订单页能显示 `delivered` 状态，但没有“确认收货”动作。生产没有承运商 webhook Edge Function；现有 `order_shipments.delivered_at` 字段本身不构成签收事件来源。
- 生产订单状态约束包含 `delivered`，物流状态约束也包含 `delivered`，但当前已核验的生产函数没有把可信物流事件 / 买家确认转换为该状态，也没有在全部卖家送达后原子聚合父订单状态。
- 退货申请状态约束虽然预留了 `return_in_transit / return_received / approved / refund_pending / refunded`，当前生产服务端没有推进这些状态的动作；正向 `order_shipments` 也没有独立退货包裹记录。
- 生产 `customer-request-refund` 为 ACTIVE v2、`verify_jwt=true`。它会调用退款申请 RPC，但响应明确返回 `provider_refund_started: false`；没有调用支付服务商退款 API。退款申请记录与退货申请没有 `order_return_request_id / order_item_id` 关联。
- 生产 `create_order_return_request` 函数当前定义只校验单次申请数量不超过购买数量；虽然生产已有“同一订单商品只能有一个未结束申请”的部分唯一索引，但函数定义没有累计校验历史已接受 / 已退款数量。候选分支迁移 `20261214010500_after_sales_remaining_quantity_guard.sql` 加入了累计数量保护，但生产只读函数定义尚未体现该保护。
- 生产订单、物流、售后和退款相关表目前均无业务样本行；不能用真实订单验证状态机或退款链路。

### 结论与阻断项

- **送达闭环未实现：** 没有可信物流事件入口、签名验证、事件去重、乱序保护、买家确认收货或父订单送达聚合。
- **退货闭环未实现：** 没有独立退货包裹、退货单号、卖家收货确认、验货记录及售后状态流转。
- **退款闭环未实现：** 现阶段只有退款申请账本，没有服务商退款执行与退款结果 webhook；卖家接受售后申请不等于退款批准或退款成功。
- **库存闭环未实现：** 退货验收与库存流水未关联。实物商品只有在退货实际到仓并验货合格后才能重新入可售库存，不能在卖家接受申请或买家提交退货单号时直接加库存。
- **累计退货数量保护存在生产差异：** 候选迁移已在分支，但生产函数尚未具备该累计校验；在修复并验证前，不能把多次售后申请的累计数量安全性视为已保障。

### 下一阶段设计约束

1. 正向物流：由经过签名验证的承运商 webhook 作为主要送达证据；按承运商事件 ID 去重，并拒绝旧事件覆盖新状态。买家确认收货可作为独立的人工兜底动作，但不得由卖家端任意设置 delivered。
2. 多卖家订单：每个卖家物流状态在事务内更新；父订单只有在所有卖家物流均已送达后才进入 delivered。若需要同一卖家拆多个包裹，先扩展 shipment / shipment_items 模型，再计算商品级部分送达，不能用一条卖家物流记录假装完整。
3. 退货物流：建立与售后申请关联的独立退货包裹记录，保存承运商、单号、发出 / 签收时间和可信事件；不可复用正向发货记录。
4. 退款执行：退款记录必须关联售后申请或订单商品行；服务端核算可退金额并使用独立幂等键调用支付服务商；只有验证通过的服务商结果事件才能把退款标记为 succeeded。
5. 库存恢复：实物退货须经实际收货与验货，通过后再用库存流水原子增加可售库存；不合格、部分退款、无需退货等情况分别处理。
6. 在隔离环境完成并发、重复事件、乱序事件、越权、退款金额边界、部分退货数量、库存回滚和支付服务商沙箱测试前，不部署这些状态迁移到生产。

- 本轮仅检查生产 Edge Function 源码、生产数据库函数定义 / 约束 / 索引及候选分支 Flutter / SQL 文件；没有调用任何订单、物流或退款写接口，没有执行生产 DDL / DML，也没有部署函数。
- 本轮未创建收费 Supabase 分支；未运行 Flutter Analyze / Tests / Build，未进行设备验收或支付服务商沙箱测试。


## 2026-12-16：集成分支冗余文档清理
- 删除重复产品规划副本 `docs/LIKEDO_MASTER_PLAN.md`，统一以根目录 `LikeDo_总产品规划与开发主文档_v1.0.md` 作为产品决定基准；详细进度以本文件为准，架构与交付审计以 `docs/ARCHITECTURE_AUDIT_2026-12-16.md` 为准。
- 删除过期的 `docs/BUILD_PLAN.md`，其里程碑状态停留在早期骨架阶段，与当前代码模块不一致。
- 删除失效的 `docs/LOCAL_INSTALL_NOTES.md`，该文件引用仓库中不存在的 `install_clean_on_mac.sh`，并包含当前远程协作流程不再使用的清空安装说明。
- 删除重复摘要 `docs/PRODUCT_BASELINE.md`，产品决定已完整纳入唯一产品基准。
- 更新 `README.md`，修正“空骨架”描述，明确当前候选版本、模块结构、生产部署边界和 CI 验证状态。
- 静态检查了 51 个 `lib/**/*.dart` 文件的 import 关系；当前没有发现可仅凭无引用证据安全删除的 Dart 源文件。因此本轮不删除任何客户端功能代码或测试。
- 未删除 Supabase 候选迁移、Edge Function 源码、Android/iOS 平台文件、测试文件或生产 Schema Snapshot。
- 当前集成分支文件树由 262 项减少为 258 项（目录项计数包含文件与目录）；PR #24 仍 Draft / Open / 未合并，mergeable=false。
- 本轮所有删除仅作用于 GitHub 集成分支，不触及用户 Mac 本地项目，也未改动生产 Supabase。

- 另外确认 PR #24 从候选版本中移除了原 main 分支的 `install_clean_on_mac.sh`。该脚本会直接 `rm -rf /Volumes/external/LikeDo`，明确提示不创建备份后再执行清空；为避免误删用户本地工程，候选版本不再保留该脚本。


## 2026-12-17：产品基准与当前交付状态更新

### 本轮代码核验

- 当前候选分支：`integration/likedo-release-candidate-20261215`。
- 当前代码基线提交（本轮开始核验时）：`c3d00c467f76fd07c6197ac7390a09a41edf6ccc`。
- PR #24：Open / Draft / 未合并，GitHub 报告 `mergeable=false`；本轮没有合并或修改 main。
- 首页顶部「商城」频道已通过 `context.push('/shop')` 进入独立商城路由；此前页面中的商城占位分支不属于正常点击路径。
- 首页 Feed Repository 对 `content_type = product` 执行排除；商城商品通过独立 `ShopRepository` 和 `products` 数据读取。首页不展示商品卡片或商品推荐。
- 首页内容流代码将普通内容作为纵向单列卡片，将短视频组成横向 Shorts shelf；直播内容已有 LIVE 标识代码。
- Create 页面源码已有短视频、长视频、图文、文字动态、合集和草稿入口。发布编辑器包含媒体选择、类型与大小校验、Storage 上传、posts / post_media 写入、草稿发布后清理及失败时尽力回滚。
- Post Detail 源码已有视频播放器初始化、播放 / 暂停、应用后台暂停，以及点赞、收藏、评论交互；账号切换时清理先前加载的作品内容。
- Shop 页面源码已有分类、商品列表、商品详情路由、购物车和商家中心入口。上述代码状态仍需真实设备和后端集成验收，不能等同于正式上线。

### CI 验证

- GitHub Actions run #878（head `c3d00c467f76fd07c6197ac7390a09a41edf6ccc`）总体结论：`success`。
- `validate` job：Flutter Analyze、测试覆盖率任务、Android Debug APK 构建与 artifact 上传均成功。
- iOS Simulator job：构建、模拟器启动与截图 artifact 均成功。
- Android emulator launch smoke job：模拟器启动步骤失败，日志显示 emulator 未能启动；该 job 在 workflow 中标记为 non-blocking，因此 run 总体仍为 success。
- 本轮没有取得真实 Android 手机设备验收证据；iOS 模拟器启动成功也不等同于 iPhone 真机验收。

### 产品基准修订

- 首页推荐流明确排除商品内容；商品发现与交易仅通过首页顶部独立「商城」入口进入商城，不在首页混合 Feed 插入商品卡片。
- 产品主文档更新为 2026-12-17 状态，补充当前首页、创作、作品详情、商城代码证据、CI 结果与后续验收重点。
- README 的 CI 状态说明已同步更新，避免继续保留此前 Runner 启动故障导致“当前 head 未验证”的过期描述。

### 仍未完成 / 上线阻断

1. Android 模拟器启动 smoke 尚未通过；需要修复 CI 模拟器环境或补充可靠替代验收。
2. Create / Post Detail 尚未完成真实设备端到端验收，包括相册权限、各媒体格式、上传中断、Storage 访问策略、视频播放和账号切换。
3. Messages 尚需双账号验证会话、Realtime、未读 / 已读和跨账号隔离。
4. 商城真实支付、支付渠道 Webhook、退款执行、退货物流与完整售后仍未形成生产闭环。
5. PR #24 仍为 Draft 且 mergeable=false；继续保持未合并状态，待冲突、审查、设备验收与后端安全验证完成后再评估。
6. 本轮没有执行生产 Supabase 写入、迁移应用、Edge Function 部署、真实订单、扣款或退款操作。


---

## 最新进度快照（2026-12-19）

> 本节优先于历史记录。代码、CI、生产部署和设备验收分开记录。

### GitHub 与自动化验证
- PR #54（Android emulator CI checkout 修复）已合并到 main，merge commit：`6e1e66598b41329952497170a0bba3c2516cef9c`。
- 合并后的 main push workflow run `50433592729` 已全部成功：
  - Flutter Analyze、Flutter tests with coverage。
  - Android Debug APK、Release APK 构建。
  - Release APK INTERNET permission 检查。
  - iOS Simulator 构建、启动和截图。
  - Android emulator 启动 smoke test。
- 该结果仅证明该提交通过 CI；不代表真机验收、生产迁移或服务端函数部署已经完成。

### 路由、游客和认证
- 已复核 main 中的可关闭 AuthDialog、游客五页导航和受保护操作登录门槛。
- 游客可进入 Home、Shorts、Create、Messages、Profile；发布、点赞、评论、关注、私信、收藏、结算等需要身份的操作要求登录。
- Messages 页面允许游客进入，但不暴露私信和群聊内容。
- 本轮源码复核未发现需要立即改动的全局路由缺陷；邮箱验证 / 深链、会话过期、账号切换仍需 Android/iOS 真机验收。

### 消息系统
- 会话列表优先使用 `get_conversation_summaries()` RPC，一次读取会话摘要和最新消息；RPC 不存在时回退到旧查询路径。
- 会话列表和单个会话均有 Supabase Realtime 订阅；账号切换时清空旧账号数据并移除订阅。
- 消息读取取最新 200 条并在客户端恢复时间顺序；已读位置依赖候选 per-member read-position schema。
- 自动化数据库测试覆盖会话成员隔离和摘要数据；双账号真机收发、断线重连、推送通知、屏蔽 / 举报仍未完成端到端验收。

### 内容媒体与 Storage
- Create 当前支持视频、图文、文字和音频发布代码；媒体上传客户端上限为 45 MiB，服务端 Storage 上限由候选迁移配置。
- 旧的多媒体草稿迁移曾只包含图像 / 视频 MIME；后续前向迁移 `20261217120000_add_audio_posts.sql` 与 `20261218100000_reconcile_audio_draft_schema.sql` 已将 MP3/M4A/AAC/WAV MIME 合并进现有 allowlist，并保留私有 bucket 与 45 MiB 上限。
- 隔离 PostgreSQL workflow 已包含音频迁移契约断言；不能据旧迁移片段推断当前候选链仍缺少音频 MIME。
- 媒体上传中断 / 重试、真机格式兼容、Storage 访问策略和发布后清理仍需完整验收。

### 商城与支付
- Checkout 目前创建订单、预留库存并尝试生成最终报价；报价规则缺失时保留估算状态，不开放付款。
- `payment-intent-create` 当前只写入服务端 payment intent 记录并返回 `payment_ready: false`，不创建支付服务商会话、不扣款。
- 候选 Airwallex webhook 包含 HMAC 验签、时间窗口、事件唯一性 / payload hash、金额币种校验和状态保护；尚未证明生产部署或 Airwallex 沙盒端到端通过。
- `customer-request-refund` 只登记退款申请并返回 `provider_refund_started: false`，不执行服务商退款。
- 商城仍不能作为正式收款 / 退款上线状态。

### 本轮审计纠正
- PR #55 曾尝试重复添加音频 MIME allowlist，深入检查后发现后续音频前向迁移已处理该问题；PR #55 已关闭且未合并，避免重复覆盖 bucket allowlist。
- 生产 Supabase 仍保持只读；本轮没有执行生产 DDL/DML、迁移、Edge Function 部署、真实订单、扣款或退款。

### 当前交付分类
- **已验证：** PR #54 合并后的 main CI 全部通过。
- **源码已存在：** 游客路由、消息基础能力、内容上传、订单 / 支付账本候选代码。
- **待集成验收：** 双账号消息、真机邮箱深链、媒体上传 / 播放、完整商城订单流程。
- **上线阻断：** 生产迁移对账、支付服务商主体资格和真实支付、真实退款、物流 / 退货 / 库存闭环、全球税务与地区合规、直播推流与审核。


## 2026-12-19 生产 Supabase 只读复核补充

### 当前生产事实
- 生产迁移登记当前返回 **35 个版本**；仓库 main 当前有 **60 个 SQL migration 文件**，其中 **25 个版本号尚未出现在生产迁移登记**。缺少登记不等于对象一定不存在；每项仍需逐对象核对。
- 当前生产 Edge Functions 为 5 个：`checkout-create-order`、`checkout-cancel-order`、`customer-request-refund`、`order-after-sales`、`seller-orders`。未发现生产 `payment-intent-create` 或 `airwallex-webhook`。
- 只读 SQL 确认生产不存在 `get_profile_mutual_following_count()`、`get_conversation_summaries()`、`create_payment_intent()` 和 `apply_verified_payment_provider_event()`。
- 生产 `post-media` bucket 仍为 private，但 `file_size_limit` 与 `allowed_mime_types` 当前均为 NULL。客户端 45 MiB 校验不等于服务端限制；候选迁移配置尚未证明已部署。
- 安全 Advisor 当前报告：`moderation_review_queue` 启用了 RLS 但没有 policy（INFO）；只读权限核验确认 anon / authenticated 均无 SELECT、INSERT、UPDATE、DELETE 权限，service_role 才有表权限，因此目前是服务端专用表，不构成客户端直接访问通道。Supabase Auth 的泄露密码保护仍关闭（WARN），需要评估开启影响后再审批。
- 性能 Advisor 报告 42 个未使用索引（INFO）。项目当前缺少真实业务负载样本，不据此批量删除索引。

### 迁移版本冲突
- 对 main 的 60 个迁移文件进行版本号扫描，发现 `20261218150000` 被两个文件重复使用：`add_post_content_categories` 与 `profile_mutual_following_count`。
- 已建立修复 PR #57：将 mutual-following migration 调整为唯一版本 `20261218160000`，并在 PostgreSQL workflow 增加迁移版本唯一性检查。PR 未合并，需等待 CI。
- 生产迁移仍禁止批量重放；25 个缺失版本要逐项核对表、函数、约束、索引、RLS、Storage 配置和数据不变量后再制定前向修复计划。

### 本轮权限边界
- 本轮只调用迁移清单、Edge Function 清单、Advisor 和 SELECT / catalog 查询。
- 未执行生产 DDL / DML、迁移、函数部署、Auth / Storage 配置变更、订单、支付或退款操作。

---

## 2026-12-19 最新生产迁移逐对象对账（只读）

### GitHub / CI 最新状态
- PR #57 已合并：修复 `20261218150000` 重复迁移版本，并加入版本唯一性 CI 检查；merge commit：`cd756bb6280d6f16a2f796203fbabb89cb0f8c91`。
- PR #58 已合并：同步主产品文档与开发进度，merge commit：`ac937dd938ccb8e04b4f793e9c7b6a93106a020e`。
- PR #57 的 Flutter / PostgreSQL / Android / iOS 验证均成功。PR #58 合并后 main push workflow run `50445938427` 在本次检查时仍在执行 Android Debug APK 构建；不能提前标记为全绿。
- PR #56 已关闭且未合并；后续由 PR #58 基于最新 main 更新文档并合并。

### 迁移登记与对象差异
- 生产迁移登记：35 个版本；main：60 个唯一版本；未登记版本仍为 25 个。
- **重要纠正：未登记版本不等于对应对象不存在。** 对生产 catalog 的 SELECT 检查已确认，部分 checkout / 售后对象和列已存在，可能来自其他已登记迁移或历史直接变更，不能按版本号缺失直接重放。
- 已在生产确认存在：`orders.shipping_address_snapshot`、`reservation_expires_at`、`reservation_released_at`、`pricing_status`、`cancellation_reason`；`order_items.variant_id`；`order_shipments`；`order_return_requests`；函数 `checkout_create_orders`、`customer_cancel_checkout_order`、`release_expired_checkout_reservations`；以及每分钟执行的 `likedo-release-expired-checkouts` cron job。
- 已确认生产缺少：`payment_intents`、`payment_provider_events`、`post_drafts`、`post_draft_media`、`post_collections`、`post_collection_items`、`post_locations`、`commerce_currency_metadata`、`commerce_tax_rules`、`commerce_shipping_rates`、`commerce_product_tax_categories`；同时 `posts.category`、`order_items.tax_category_snapshot`、`conversation_members.last_read_at` 尚不存在。
- 已确认生产函数缺少：`create_payment_intent`、`apply_verified_payment_provider_event`、`link_payment_transaction_to_intent`、`get_profile_mutual_following_count`、`get_conversation_summaries`、`seller_update_order_fulfillment`、`save_post_collection`、`calculate_order_quote` / 最终报价相关函数。
- 注意：生产存在旧版 `mark_conversation_read` 函数，但 `conversation_members.last_read_at` 不存在；不能据函数同名推断逐成员已读迁移已应用。生产存在 `private.can_read_post_media(text)`，但草稿表和后续多媒体草稿 schema 未确认存在。
- 生产 `post-media` bucket 仍为 private，服务端 `file_size_limit` 与 `allowed_mime_types` 均为 NULL；候选迁移的 45 MiB / MIME 配置尚未进入生产。
- 当前生产 Edge Functions 仅 5 个：`checkout-create-order`、`checkout-cancel-order`、`customer-request-refund`、`order-after-sales`、`seller-orders`；未发现 `payment-intent-create` 与 `airwallex-webhook`。

### 25 个未登记版本（只作为核对清单，不是执行清单）
- Checkout / 售后 / 支付：`20261214010100`、`20261214010200`、`20261214010300`、`20261214010400`、`20261214010500`、`20261214020000`、`20261214020100`、`20261214020200`、`20261214020300`、`20261214020400`。
- SKU、草稿、合集、购物车、履约：`20261216070000`、`20261216073000`、`20261216090000`、`20261216100000`、`20261216110000`、`20261216120000`。
- 消息已读、音频、退款 / Webhook、分类、互关、附近、会话摘要：`20261217100000`、`20261217120000`、`20261218100000`、`20261218110000`、`20261218130000`、`20261218150000`、`20261218160000`、`20261218170000`、`20261218180000`。
- 以上逐项需要核对完整函数定义、表 / 列、约束、索引、RLS policy、GRANT、Storage 配置、触发器、cron 与数据不变量。对已有对象应比较定义和权限，不得简单 CREATE / ALTER 重放。

### 本轮权限边界
- 本轮只读取 GitHub 文件、迁移登记、PostgreSQL catalog / information_schema、Storage bucket 元数据与 cron 清单。
- 未执行生产 DDL / DML、迁移、Storage / Auth 配置变更、Edge Function 部署、订单、扣款或退款。
### 对同名函数与 Storage helper 的定义级差异
- 生产 `private.mark_conversation_read(uuid)` 仍更新 `messages.read_at`，没有写入 `conversation_members.last_read_at`；因此生产仍是消息行级已读，不是候选的逐成员已读位置。
- 生产 `private.can_read_post_media(text)` 只匹配 `posts.media_url` 与 `post_media.object_path`，未覆盖候选迁移增加的 `posts.thumbnail_url` 与 `post_media.thumbnail_path`；私有缩略图签名 URL 授权不能按候选实现视为已上线。
- 生产 `customer_request_refund(...)` 当前 advisory lock key 仍按 customer ID + idempotency key 组合；候选 `20261218110000_harden_customer_refund_requests.sql` 改为全局退款幂等键锁。该版本未登记，生产函数定义也尚未同步到候选版本。
- 以上是函数定义级差异，不只是迁移登记差异。需单独设计向前兼容迁移并在隔离环境验证；不得直接重放原迁移文件。

## 2026-12-19 API 数据库权限加固进展

- PR #60 已合并至 main，merge commit：`378dc435ce5bbbe0d1c5a27c907aaba0b2bd8ae8`。
- 合并前的生产只读 catalog / privilege 核验发现：API 角色 `anon` 与 `authenticated` 对若干 public 表具有非必要的 `TRUNCATE` 权限；部分表还授予了 `REFERENCES`、`TRIGGER`，PostgreSQL 17 环境下另有 `MAINTAIN`。RLS 不会阻止 `TRUNCATE`，因此不能只以 RLS 已开启作为安全结论。
- PR #60 新增前向迁移 `20261219120000_revoke_client_table_maintenance_privileges.sql`，撤销现有 public 表上 anon / authenticated 的 `TRUNCATE`、`REFERENCES`、`TRIGGER`，并修正 postgres 作为表 owner 时的默认权限；PostgreSQL 17 下同时处理 `MAINTAIN`。普通业务读写授权保留。
- PR #60 的 PostgreSQL 17 专项测试、完整 PostgreSQL migration workflow、Flutter / Android / iOS CI 均通过。PR 合并后 main push workflow run `50458413426` 已全部通过：Flutter Analyze / Tests、Android Debug / Release 构建、Android 模拟器启动 smoke、iOS 模拟器构建与启动截图均成功。
- 只读核验确认当前 26 张 public 表的 owner 均为 `postgres`；生产另存在 `supabase_admin` 的 public schema 默认 ACL，但 postgres 角色无权修改该角色的默认 ACL，当前没有 supabase_admin 所有的 public 表。该默认 ACL 作为后续 Supabase 管理角色创建对象时的独立待核查项，不宣称已修复。
- **生产安全边界：** PR 合并只更新仓库代码，不会自动执行 Supabase migration。本次没有在生产应用该迁移，也没有执行任何生产 DDL / DML、Storage / Auth 配置变更或 Edge Function 部署。生产权限仍需安排受控变更窗口并在执行后重新核验。


## 2026-12-19 生产媒体授权与退款函数定义复核（只读）

### 私有媒体 / 缩略图授权
- 重新读取生产 `pg_get_functiondef`：`private.can_read_post_media(text)` 当前只匹配 `posts.media_url` 与 `post_media.object_path`，没有匹配 `posts.thumbnail_url` 或 `post_media.thumbnail_path`。
- 生产 Storage SELECT policies `guest_read_public_post_media`（anon）和 `post_media_read_v2`（authenticated）均调用该 helper。因此缺失缩略图路径不仅是客户端显示问题，也会影响私有 bucket 中缩略图的授权读取；候选迁移 `20261218100000_reconcile_audio_draft_schema.sql` 已包含前向 helper 定义，但尚未部署。
- 修复验收必须覆盖：公开作品主媒体与缩略图、仅关注者可见作品、私密作品作者本人、非关注者 / 非作者拒绝、匿名访客访问公开内容、伪造其他用户 object path 拒绝。不能只验证 SQL 函数返回值，还要通过 Storage signed URL / object download policy 验证真实访问结果。

### 退款申请函数
- 重新读取生产 `pg_get_functiondef`：生产 `public.customer_request_refund(...)` 仍使用 `customer_id + idempotency_key` 组成 advisory lock；候选 `20261218110000_harden_customer_refund_requests.sql` 改为全局 idempotency key 锁，并在幂等重放时额外校验金额和原因。
- 生产函数当前锁定顺序为订单后支付交易；候选函数改为支付交易后订单，并声明与候选 webhook 的锁顺序保持一致。隔离环境必须对照实际 webhook 锁顺序验证，避免并发死锁。
- 生产函数的 `search_path` 为 `public, pg_temp`；候选函数使用空 `search_path` 并对内置函数显式使用 `pg_catalog`，降低 SECURITY DEFINER 对象解析风险。
- 生产函数 ACL 当前为 postgres / service_role 执行，未授予 anon / authenticated；候选迁移继续保留 service_role-only 执行边界。生产退款申请仍只是记账，不会触发支付服务商退款。

### 变更边界与下一步
- 本次只读取生产函数定义、函数 ACL 和 Storage 对象读取策略；没有调用写接口或修改生产对象。
- 上述候选迁移不能直接按文件顺序重放。应在隔离 PostgreSQL / Supabase 环境执行候选前向迁移，验证 Storage policy、函数 ACL、幂等冲突、跨客户同 key 并发、相同 key 重试、支付 / 订单锁顺序和剩余可退金额边界，再形成单独生产变更方案。
- 未经单独明确批准，不在生产执行 DDL / DML、迁移、Storage / Auth 配置变更或 Edge Function 部署。


## 2026-12-19 退款 / 媒体授权自动化验证更新

### GitHub PR 与 CI
- PR #63（退款幂等键冲突、跨客户 key 复用、退款 / Webhook 锁顺序验证）已通过 PostgreSQL 隔离测试与 Flutter CI，并已 squash 合并。
- PR #64（媒体缩略图授权矩阵）已通过完整 Flutter CI、Android Debug / Release 构建、Android emulator launch smoke、iOS Simulator build / launch，以及 PostgreSQL 16 生产形状隔离测试，并已 squash 合并。
- PR #64 的 PostgreSQL 测试实际应用候选音频 / 草稿 reconciliation 迁移，并覆盖公开 legacy media、私密作品作者权限、关注者可见媒体、非关注者拒绝、缩略图路径和伪造路径拒绝。
- 合并后 main Flutter CI run 50481136797：Flutter Analyze、测试覆盖、Android Debug / Release APK、Release INTERNET 权限检查、iOS Simulator build / launch 均成功；Android emulator smoke job 曾因 ADB 与模拟器系统服务 Broken pipe 导致 APK 安装失败。该 job 是 non-blocking。PR #64 对应验证 run 50481226426 的 Android emulator smoke 全部成功，属于间歇性 Runner / emulator 稳定性问题，不能据单次失败认定应用安装缺陷。
- PR #64 的生产形状 PostgreSQL workflow run 50481226417 所有任务成功，包括生产 schema fixture reconciliation、退款、Webhook 状态、SKU checkout 并发、卖家履约、消息摘要、音频草稿与迁移版本唯一性。

### 最新生产只读核查补充
- 生产 Storage guest_read_public_post_media（anon）和 post_media_read_v2（authenticated）仍通过 private.can_read_post_media(name) 执行读取授权；生产 private schema 当前对 anon / authenticated 均有 USAGE，helper 也需供 Storage policy 执行。
- 因此不能简单撤销 private schema USAGE 或 helper EXECUTE 来关闭 RPC，否则可能破坏 Storage policy 的执行。是否能从 PostgREST RPC 暴露面直接调用该 helper，仍需核对 Supabase API exposed schemas 配置；当前不能仅凭 schema USAGE 推断 private schema 已暴露给 REST API。
- 当前 CI 的 SQL 断言验证 helper 的授权逻辑，不等同于真实 Supabase Storage signed URL / object download 集成验收。后者仍未完成。

### 当前交付边界
- 已合并并自动化验证：PR #63 退款并发 / 幂等测试；PR #64 媒体主文件 / 缩略图授权矩阵测试。
- 仍待生产变更：生产媒体 helper、退款函数、post-media bucket MIME / 文件大小限制等候选修复尚未部署；生产迁移版本与对象差异仍需逐项对账。
- 仍待集成：Supabase Storage signed URL / 实际 object download、Android / iOS 真机邮箱深链与双账号消息验收。
- 支付上线阻断：生产仍未部署 payment intent / Airwallex webhook；候选 payment intent 当前不创建服务商 checkout session，退款函数也只登记申请、不执行服务商退款。
- 本轮仅合并 GitHub 测试与文档相关代码，并执行生产只读 catalog / policy 查询；没有生产 DDL / DML、migration、Storage / Auth 配置变更、Edge Function 部署、真实订单、扣款或退款。


## 2026-12-19 Supabase Auth 安全顾问复核

- Supabase 当前 security issues（warning 及以上）返回 1 项：Auth 的 Leaked Password Protection 未启用。该能力会阻止用户设置已在公开泄露数据集中出现的密码。
- 这是生产 Auth 项目设置，不是数据库迁移；本轮没有修改 Auth 配置。启用前需在 Supabase Auth 密码安全设置中确认策略，并安排一次注册 / 密码修改回归验证。
- moderation_review_queue 的 RLS enabled/no policy 属 INFO 提示；此前只读审计已确认 anon / authenticated 无表访问权限，因此当前客户端访问仍被拒绝。不得为了消除提示而给客户端开放审核队列。
- Supabase security / performance / health checks 本轮均返回 complete；warning 级别发现仅为 leaked password protection disabled。
- 当前仍未执行任何生产写操作。


## 2026-12-19 Storage 生产只读复核补充

- 生产 bucket 状态：`post-media` 为 private，当前有 2 个对象；`avatars` 为 public，当前对象数为 0。
- 生产 `post-media` 的 `file_size_limit` 与 `allowed_mime_types` 目前均为 NULL（未设置限制）。仓库候选迁移已设计 45 MiB 上限及音视频 MIME allowlist，但尚未部署生产。
- 生产 `private.can_read_post_media(text)` 当前仍只检查 `posts.media_url` 与 `post_media.object_path`，未检查 `posts.thumbnail_url` / `post_media.thumbnail_path`。因此私有 bucket 缩略图读取授权尚未由生产 helper 覆盖；PR #64 的隔离测试不代表生产已修复。
- 本轮只读查询到对象元数据，没有读取对象内容，也没有生成 Storage signed URL 或执行下载。当前可用 Supabase connector 没有 Storage 对象上传 / signed URL / 下载操作，因此真实 Storage API 端到端验收仍待具备可调用 Storage 客户端的隔离测试环境。
- 不应把 SQL 元数据查询、helper 函数隔离测试或 RLS policy 检查描述为真实对象下载成功。
- 未执行生产写操作；未应用 bucket 限制或 thumbnail helper 迁移。
