# 复古物语模组库

**简体中文** | [English](README.en.md)

为 Discourse 提供复古物语官方模组库卡片、机器人介绍帖和本站评论区。通过官方 API 获取模组，用户首次打开项目时由机器人创建话题，回复即可参与讨论。

[项目仓库](https://github.com/vscn-studio/discourse-vsmod) · [问题反馈](https://github.com/vscn-studio/discourse-vsmod/issues) · [官方模组库](https://mods.vintagestory.at/)

## 功能

- 按关键词、游戏版本、多个标签和作者筛选，支持最近更新、热门和下载量排序。
- 列表支持切换“模组”“服务器调整”和用户发布的“整合包”，官方项目支持关键词与 AI 搜索。
- 使用原生话题编辑器发布整合包，支持导入、编辑和下载 MVL 的 `modpack.json`。
- 话题展示介绍、截图、作者、标签、兼容版本、更新日志和文件下载。
- 提供下载加速和一键安装，各文件使用对应的模组 ID 与版本。
- 使用 Discourse 原生回复、权限和管理功能，官方评论数显示在卡片中。
- 自动同步介绍和文件，保留回复与修订历史，更新时避免顶帖。
- 提供简体中文和英文界面，对接 Discourse AI 话题翻译及语义搜索。
- 支持订阅新模组日报，以及按模组选择收藏、站内更新通知和邮件通知。

**一个官方模组页面对应一个本站话题。** 同一页面可以包含多个游戏内模组 ID，也可以没有模组 ID。映射使用官方页面编号 `assetid`。

## 整合包

在插件设置中选择独立的“整合包话题分类”。在模组库切换到“整合包”，点击“发布整合包”，标题填写名称，正文填写介绍。每行代表一个版本。点击“添加模组”搜索并选择具体版本，点击模组数量展开清单，可逐项删除。

在该行的版本设置中填写整合包版本和游戏版本，上传或复用图标，并可多选配置文件。配置路径相对于 MVL 的 `ModConfig` 目录。上传文件遵循站点的 `authorized_extensions` 设置，管理员可按需允许 `json`、`cfg` 等扩展名。导入该版本的 `modpack.json` 可载入模组清单、版本号及资源引用。清单中引用的本地文件需另行选择上传。

编辑首帖并“添加版本”即可发布更新，首行为最新版。话题的“版本”页签提供每个版本的模组清单、清单文件下载和 MVL 一键下载。两种下载均包含所选版本的模组、图标和配置文件地址。

## 环境要求

- Discourse `2026.5.0` 或更新版本，开发参考版本为 `2026.5.0-latest`。
- 标准 Discourse 数据库、Redis 和 Sidekiq 环境，Sidekiq 负责自动同步。
- 服务端可访问 `https://mods.vintagestory.at/api` 和官方模组列表，接口无需密钥。
- 浏览器可访问官方图片 CDN，以及官方文件地址或配置的下载加速服务。
- 使用 AI 功能时安装并配置 Discourse AI。

## 安装

### Docker 部署

在 Discourse 部署目录的 `containers/app.yml` 中，将克隆命令加入 `hooks.after_code`。已有该配置时合并到现有列表。

```yaml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/vscn-studio/discourse-vsmod.git
```

在部署目录执行重建。标准路径为 `/var/discourse`，自定义安装使用实际路径和容器名称。

```sh
cd /var/discourse
./launcher rebuild app
```

后续更新也通过重建获取插件代码并执行迁移。

### 开发环境

从 Discourse 仓库根目录运行以下命令，然后重启 Rails、前端开发服务器和 Sidekiq。

```sh
git clone https://github.com/vscn-studio/discourse-vsmod.git plugins/discourse-vsmod
RAILS_ENV=development bundle exec rake db:migrate
```

## 配置

在管理员站点设置中搜索 `vsmod`，或打开“复古物语模组库”设置分类。

1. 准备模组分类，配置用户的查看、回复权限，并设置 `vsmod_category_id`。
2. 将 `vsmod_bot_username` 设为已有机器人账号，默认使用 `system`。账号需要在目标分类建帖并持续编辑首帖的权限。
3. 开启 `vsmod_enabled`，访问 `/moddb` 或侧边栏的“复古物语模组库”。

| 设置                                      | 默认值   | 用途                                       |
| ----------------------------------------- | -------- | ------------------------------------------ |
| `vsmod_enabled`                           | `false`  | 启用页面、接口和同步                       |
| `vsmod_category_id`                       | 空       | 新建模组话题所属分类                       |
| `vsmod_bot_username`                      | `system` | 创建、同步首帖的已有账号                   |
| `vsmod_download_cdn_host`                 | 空       | 下载加速域名或 HTTP(S) 源地址              |
| `vsmod_download_notice_html`              | 空       | CDN 下载确认弹窗的 HTML 提示               |
| `vsmod_download_support_url`              | 空       | 下载确认弹窗中的赞助链接                   |
| `vsmod_catalog_cache_minutes`             | `10`     | 列表缓存分钟数，范围 1–120                 |
| `vsmod_sync_interval_minutes`             | `60`     | 项目同步间隔分钟数，范围 15–1440           |
| `vsmod_daily_email_enabled`               | `false`  | 启用用户订阅的日报                         |
| `vsmod_daily_email_timezone`              | `UTC`    | 日报统计和发送时区                         |
| `vsmod_daily_email_include_server_tweaks` | `false`  | 日报及测试邮件包含服务器调整               |
| `vsmod_daily_email_hour`                  | `8`      | 日报发送小时，统计前一天新建项目           |
| `vsmod_email_activity_mode`               | `always` | 始终、离站后或近期活跃时发送               |
| `vsmod_email_activity_hours`              | `24`     | 离站或近期活跃的小时阈值                   |
| `vsmod_email_max_inactive_days`           | `-1`     | 最大不活跃天数，-1 继承 Discourse 摘要设置 |
| `vsmod_embedding_batch_size`              | `20`     | 每次语义索引任务处理的项目数               |

### 日报与模组更新

用户可在邮件偏好中订阅日报。日报以官方项目创建时间作为发布时间，按配置时区统计前一天的新项目。管理员可在插件详情页填写测试邮箱并发送测试邮件。模组话题底部可选择不收藏、静默收藏、收藏并接收站内通知，或同时接收邮件。

日报及测试邮件默认排除“服务器调整”。开启 `vsmod_daily_email_include_server_tweaks` 可将其加入日报。

日报和更新邮件使用 Discourse 摘要邮件样式，按用户语言通过 Discourse AI 翻译名称、简介和标签。需要启用 AI 翻译并配置短文本翻译代理和额度。翻译失败会重试，待发送任务最多保留三天。邮件遵循站点邮件限制、用户偏好和访问权限。

### 下载加速

将 `vsmod_download_cdn_host` 设置为 `cdn.example.com`、`https://cdn.example.com` 或带端口的 `https://cdn.example.com:8443`。纯域名默认使用 HTTPS，加速服务需代理官方 `https://mods.vintagestory.at/download/` 路由。

插件使用官方 API 的 `fileid` 和编码后的文件名构造下载路径，再替换协议、域名和端口。生成的地址形如 `https://cdn.example.com/download/12345/example.zip`。

设置允许末尾 `/`，路径前缀、凭据、查询参数和片段会使配置无效。已有官方 `/download/` 链接保留路径、查询参数和片段。清空设置后使用快照中的上游地址。

升级后，既有话题需同步一次以补齐文件编号，再刷新页面。缺少编号时使用快照地址。同步也会将旧快照中固化的 CDN 地址恢复为上游地址。

CDN 下载会先显示确认弹窗。使用 `vsmod_download_notice_html` 编辑提示内容，支持段落、列表和链接，显示时会过滤不安全的 HTML。留空使用默认提示。`vsmod_download_support_url` 可填写完整的 HTTP(S) 赞助地址，留空隐藏赞助按钮。

### 测试邮件排查

插件详情页的“日报测试”可向指定邮箱发送测试邮件。失败时弹窗显示失败阶段、异常类型和日志入口，需要管理员账号访问。

- `/logs` 查看错误详情，可搜索 `discourse-vsmod`、`VsmodTestEmail` 或 `AiMetadata`。
- `/admin/email-logs` 查看已发送和跳过的邮件记录。
- `/sidekiq` 查看后台任务排队情况。测试邮件任务关闭自动重试，失败后可能不会出现在重试列表中。

AI 翻译阶段失败时，在 Discourse AI 设置中检查 `discourse_ai_enabled`、`ai_translation_enabled`、`ai_translation_short_text_translator_agent` 和对应模型，确认内容本地化支持语言已配置，以及模型连接和额度可用。邮件发送阶段失败时，查看邮件日志和 `/logs` 中的 SMTP 异常。

### AI 话题翻译

在 Discourse AI 中启用帖子翻译，让翻译范围包含模组分类，并启用 `ai_translation_include_bot_content` 以翻译机器人首帖。新版通过 `ai_translation_category_scope` 设置分类范围，旧版使用 `ai_translation_target_categories`。如果当前版本提供额外的帖子翻译长度上限，插件会在向首帖附加更新日志时应用该上限。

介绍页保留完整上游正文。显示译文时，正文顶部的“查看原文”默认折叠。首帖先收录介绍，再用剩余篇幅收录近期更新日志，文件页按发布编号 `releaseid` 匹配译文和原文。

既有话题在下次同步时修复正文。首帖只容纳节选、译文过期或某版日志缺少译文时，页面显示完整原文。登录用户可在启用了翻译的模组分类中按需翻译这段介绍或单个版本的日志。结果按原文和目标语言缓存，相关内容变动后可重新翻译。

### AI 语义搜索

在 Discourse AI 中启用以下设置，并配置有效的 `ai_embeddings_selected_model`。

- `discourse_ai_enabled`
- `ai_embeddings_enabled`
- `ai_embeddings_semantic_search_enabled`

模组库搜索框旁会显示“搜索方式”。选择“AI 语义搜索”，输入自然语言需求即可查找相关模组。插件后台逐批为官方完整目录建立向量索引，包括尚未创建本站话题的项目，结果按相关性排序。

向量由 Discourse AI 配置的模型生成，模型或目录内容变化后自动重新索引。关键词模式使用官方 API 的筛选和排序，搜索方式保存在 URL 中。

## 使用与同步

列表默认按最近更新排序，每页 24 个项目，筛选条件和页码保存在 URL 中。多个标签按交集匹配。插件缓存官方完整匹配列表后分页，接口异常时可使用 24 小时内的缓存。

结果数量左侧可切换“模组”和“服务器调整”，默认显示“模组”。旧版官方 API 将两类都标为 `mod`，插件补充读取官方服务器调整列表，按页面编号和页面别名匹配分类，并与目录共用缓存时长。

访客可浏览列表和有权查看的既有话题。首次创建话题需要登录，并具有目标分类的查看、回复权限。创建操作使用 POST，沿用 Discourse 的 CSRF、只读模式、权限检查和用户限流。

首帖保存官方原文，经 Discourse HTML 转 Markdown 和 PrettyText 处理，避免上游提及触发本站提醒。界面文案、运行环境和已收录标签随界面语言显示，日期采用 Discourse 本地化格式。首帖标题后缀和字段使用站点默认语言，并在同步时更新。

一键安装依赖复古物语客户端的协议支持，需要 `1.18.0-rc.1` 或更新版本。macOS 不支持该协议，缺少模组 ID 或版本无效的文件可使用普通下载。

Sidekiq 每五分钟检查到期项目，按 `vsmod_sync_interval_minutes` 同步。介绍或文件变化时更新首帖，保留修订历史，避免顶帖和编辑通知。下载量等计数变化只刷新快照。

**自动同步会覆盖首帖中的人工编辑，本站补充内容请放在回复中。** 同步遵循隐藏、删除、关闭、归档和锁定状态，话题硬删除后仍保留映射。

官方返回 404 时保留历史内容和本站回复，标记来源不可用并停用详情页下载按钮。网络异常时保留最近成功的内容，约 15 分钟后重试。停用插件后，原生首帖仍保留介绍、已收录日志和官方页面链接。

在 Rails 控制台可查看 `DiscourseVsmod::Project` 的 `asset_id`、`api_mod_id`、`topic_id`、`synced_at` 和 `last_error`。手动同步使用官方页面编号。

```ruby
Jobs.enqueue(:vsmod_sync_project, asset_id: 12034)
```

### 官方标识

| 字段                             | 含义             | 用途                               |
| -------------------------------- | ---------------- | ---------------------------------- |
| `assetid`                        | 模组页面编号     | 卡片与话题的唯一映射               |
| 数字 `modid`                     | API 项目记录编号 | 请求 `/api/mod/:modid`             |
| `modidstrs[]`、文件的 `modidstr` | 游戏内模组标识   | 展示与一键安装                     |
| `releaseid`                      | 发布记录编号     | 更新日志对应关系                   |
| `fileid`                         | 文件编号         | 构造 `/download/<fileid>/<文件名>` |

列表通过页面编号查找数字 `modid`，获取详情后校验 `assetid`，同时从发布文件收集游戏内标识。分布式锁和数据库唯一索引避免并发建帖产生重复话题。

## 开发与检查

以下命令使用 POSIX shell。在插件目录安装前端依赖并检查，Ruby 检查需要 `rubocop-discourse` 和 Syntax Tree。

```sh
pnpm install --frozen-lockfile
pnpm lint
rubocop
git ls-files -z -- '*.rb' | xargs -0 stree check
```

从完整 Discourse 开发环境的仓库根目录运行迁移和集成测试。

```sh
RAILS_ENV=test LOAD_PLUGINS=1 bundle exec rake db:migrate
LOAD_PLUGINS=1 bundle exec rspec plugins/discourse-vsmod/spec
LOAD_PLUGINS=1 bin/qunit --standalone --target discourse-vsmod
```

服务层独立测试可从插件目录运行，需要 `rspec`、`webmock`、`activesupport`、`nokogiri` 和一份 Discourse 源码。

```sh
VSMOD_STANDALONE=1 DISCOURSE_REFERENCE=/path/to/discourse rspec spec/lib
```

独立测试使用模拟 HTTP 请求和 Discourse HTML 转换器，替换数据库外围与 PrettyText。权限、数据库、首帖净化、同步和前端集成需在完整 Discourse 环境中验证。

## 反馈与许可证

反馈时请附上 Discourse 版本、复现步骤、对应官方模组页面和已去除敏感信息的日志。[提交问题](https://github.com/vscn-studio/discourse-vsmod/issues)

作者为 HansJack，项目采用 GPL-2.0-only 许可证。[许可证全文](LICENSE)
