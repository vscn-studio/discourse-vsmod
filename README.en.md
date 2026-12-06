# VintageStory ModDB

[简体中文](README.md) | **English**

Bring official Vintage Story mod cards, bot-authored introductions, and local discussions to Discourse. The plugin fetches projects through the official API and creates a topic when a user first opens a project. Topic replies serve as local comments.

[Repository](https://github.com/vscn-studio/discourse-vsmod) · [Report an issue](https://github.com/vscn-studio/discourse-vsmod/issues) · [Official ModDB](https://mods.vintagestory.at/)

## Features

- Filter by keyword, game version, multiple tags, and author. Sort by latest update, popularity, or downloads.
- Switch between Mods, Server tweaks, and user-published Modpacks. Official projects support keyword and AI search.
- Publish modpacks through the native composer and import, edit, and download MVL `modpack.json` manifests.
- Display descriptions, screenshots, authors, tags, compatible versions, changelogs, and files in native topics.
- Accelerate downloads and offer one-click installation using each file's mod identifier and version.
- Use Discourse replies, permissions, and moderation, with official comment counts shown on cards.
- Sync descriptions and files while preserving replies and revision history, without bumping topics.
- Provide Simplified Chinese and English interfaces, with Discourse AI topic translation and semantic search integration.
- Subscribe to a daily digest of new projects and select favorites, in-site update notifications, and email notifications per mod.

**One official project page maps to one local topic.** A page can contain multiple in-game mod identifiers or none at all. Topic mapping uses the official page ID, `assetid`.

## Modpacks

Select a separate modpack topic category in the plugin settings. Open Modpacks and click Publish modpack. Use the title for the name and the body for the introduction. Each row represents one release. Click Add mod to search the catalog and select a version. Click the mod count to expand the list and remove individual entries.

In release settings, enter the pack and game versions, upload or reuse an icon, and select multiple configuration files. Paths are relative to MVL’s `ModConfig` directory. Uploads follow the forum’s `authorized_extensions` setting. Administrators can allow extensions such as `json` and `cfg` there. Import a release’s `modpack.json` to load its mod list, versions, and resource references. Select any referenced local files for upload.

Edit the first post and add a version to publish an update. The first row is the latest release. The Versions tab offers an expandable mod list, a manifest download, and a one-click MVL link for each release. Both downloads include the selected release’s mods and links to its icon and configuration files.

## Requirements

- Discourse `2026.5.0` or later, developed against `2026.5.0-latest`.
- A standard Discourse database, Redis, and Sidekiq setup. Sidekiq handles automatic synchronization.
- Server access to `https://mods.vintagestory.at/api` and the official project list. The API requires no key.
- Browser access to the official image CDN and either official file URLs or the configured download service.
- Discourse AI installed and configured to use the AI features.

## Installation

### Docker deployment

Add the clone command to `hooks.after_code` in `containers/app.yml` under your Discourse deployment directory. Merge it into the existing list when that section already exists.

```yaml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/vscn-studio/discourse-vsmod.git
```

Rebuild from the deployment directory. The standard path is `/var/discourse`. Custom installations use their actual path and container name.

```sh
cd /var/discourse
./launcher rebuild app
```

Subsequent rebuilds also fetch plugin updates and run migrations.

### Development environment

Run these commands from the Discourse repository root, then restart Rails, the frontend development server, and Sidekiq.

```sh
git clone https://github.com/vscn-studio/discourse-vsmod.git plugins/discourse-vsmod
RAILS_ENV=development bundle exec rake db:migrate
```

## Configuration

Search for `vsmod` in the administrator site settings, or open the VintageStory ModDB settings category.

1. Prepare a mod category, configure view and reply permissions, and select it in `vsmod_category_id`.
2. Set `vsmod_bot_username` to an existing bot account. The default is `system`. The account needs permission to create topics in the destination category and keep editing their first posts.
3. Enable `vsmod_enabled`, then visit `/moddb` or select VintageStory ModDB in the sidebar.

| Setting                                   | Default  | Purpose                                                         |
| ----------------------------------------- | -------- | --------------------------------------------------------------- |
| `vsmod_enabled`                           | `false`  | Enable the page, endpoints, and sync                            |
| `vsmod_category_id`                       | Empty    | Category for newly created mod topics                           |
| `vsmod_bot_username`                      | `system` | Existing account that creates and syncs first posts             |
| `vsmod_download_cdn_host`                 | Empty    | Download acceleration domain or HTTP(S) origin                  |
| `vsmod_download_notice_html`              | Empty    | HTML notice in the CDN download confirmation                    |
| `vsmod_download_support_url`              | Empty    | Sponsorship link in the download confirmation                   |
| `vsmod_catalog_cache_minutes`             | `10`     | Catalog cache duration, 1–120 minutes                           |
| `vsmod_sync_interval_minutes`             | `60`     | Project sync interval, 15–1440 minutes                          |
| `vsmod_daily_email_enabled`               | `false`  | Enable the opt-in daily digest                                  |
| `vsmod_daily_email_timezone`              | `UTC`    | Time zone for digest dates and delivery                         |
| `vsmod_daily_email_include_server_tweaks` | `false`  | Include server tweaks in daily digests and test emails          |
| `vsmod_daily_email_hour`                  | `8`      | Delivery hour for the previous day's new projects               |
| `vsmod_email_activity_mode`               | `always` | Send always, after absence, or to recently active users         |
| `vsmod_email_activity_hours`              | `24`     | Activity threshold in hours                                     |
| `vsmod_email_max_inactive_days`           | `-1`     | Maximum inactive days, -1 inherits the Discourse digest setting |
| `vsmod_embedding_batch_size`              | `20`     | Projects processed per semantic indexing job                    |

### Daily digest and mod updates

Users can subscribe to the digest in their email preferences. The digest uses the official project creation time as its publication date and includes projects created on the previous day in the configured time zone. Administrators can enter a test address and send a test email from the plugin details page. The topic footer offers no favorite, a silent favorite, a favorite with in-site notifications, or a favorite with both notifications and email.

Daily digests and test emails exclude Server tweaks by default. Enable `vsmod_daily_email_include_server_tweaks` to include them.

Digest and update emails use Discourse summary email styling and translate names, summaries, and tags into the user's language through Discourse AI. Enable AI translation and configure a short-text translation agent and credits. Failed translations are retried and pending deliveries expire after three days. Site email restrictions, user preferences, and access permissions apply.

### Download acceleration

Set `vsmod_download_cdn_host` to `cdn.example.com`, `https://cdn.example.com`, or an origin with a port such as `https://cdn.example.com:8443`. Bare domains use HTTPS. The acceleration service must proxy the official `https://mods.vintagestory.at/download/` route.

The plugin builds the download path from the official API's `fileid` and URL-encoded filename, then replaces the scheme, host, and port. Generated links follow the form `https://cdn.example.com/download/12345/example.zip`.

A trailing `/` is accepted. Path prefixes, credentials, query strings, and fragments make the setting invalid. Existing official `/download/` URLs retain their paths, query strings, and fragments. Clearing the setting uses the upstream URLs stored in the snapshot.

After upgrading, sync existing topics once to populate file IDs, then refresh the page. Snapshots without file IDs use their stored URLs. Sync also restores upstream URLs in older snapshots with previously rewritten CDN URLs.

CDN downloads display a confirmation dialog. Set `vsmod_download_notice_html` to customize the notice with paragraphs, lists, and links. Unsafe HTML is filtered before display. An empty value uses the default notice. Set `vsmod_download_support_url` to a complete HTTP(S) sponsorship URL, or leave it empty to hide the sponsorship button.

### Troubleshooting test emails

Use the daily digest test action on the plugin details page to send a test email to a specified address. Failed tests display the processing stage, exception type, and log links. Administrator access is required.

- `/logs` shows error details. Search for `discourse-vsmod`, `VsmodTestEmail`, or `AiMetadata`.
- `/admin/email-logs` shows sent and skipped email records.
- `/sidekiq` shows queued background jobs. Test emails have automatic retries disabled, so failed tests may be absent from the retry list.

For AI translation failures, check `discourse_ai_enabled`, `ai_translation_enabled`, `ai_translation_short_text_translator_agent`, and its model in the Discourse AI settings. Confirm that content localization supported languages are configured and that the model connection and credits are available. For delivery failures, check email logs and SMTP exceptions in `/logs`.

### AI topic translation

Enable post translation in Discourse AI, include the mod category in the translation scope, and enable `ai_translation_include_bot_content` to translate bot-authored first posts. Current versions use `ai_translation_category_scope` to set the scope. Older versions use `ai_translation_target_categories`. When Discourse AI provides a separate post length limit, the plugin applies it when adding release notes to the first post.

The description tab retains the complete upstream text. When a translation is displayed, readers can expand the original above it. The first post gives the description priority and uses the remaining space for recent release notes. The files tab matches each translation and original by `releaseid`.

Existing topics receive the repaired content on their next sync. If the post contains an excerpt, its translation is outdated, or a release has no translation, readers see the complete original. Signed-in readers in translation-enabled mod categories can translate the full description or individual release notes on demand. Results are cached by source content and target language.

### AI semantic search

Enable the following Discourse AI settings and configure a valid `ai_embeddings_selected_model`.

- `discourse_ai_enabled`
- `ai_embeddings_enabled`
- `ai_embeddings_semantic_search_enabled`

A search mode selector appears beside the catalog search field. Select AI semantic search and enter a natural-language request to find relevant mods. Background jobs build embeddings in batches for the full official catalog, including projects without local topics, and order results by relevance.

Embeddings use the model configured in Discourse AI. Model or catalog content changes trigger reindexing. Keyword mode uses the official API's filtering and sorting. The search mode is stored in the URL.

## Usage and synchronization

The catalog defaults to latest update order with 24 projects per page. Filters and pagination are stored in the URL. Multiple tags use AND matching. The plugin caches the complete matching list before paginating and can use cached results from the last 24 hours when requests fail.

The category switch to the left of the result count defaults to Mods and also offers Server tweaks. The legacy official API labels both categories as `mod`, so the plugin reads the official Server tweaks list and matches project page IDs and URL aliases. Classification uses the catalog cache duration.

Guests can browse the catalog and topics they have permission to view. Creating a topic requires login and permission to view and reply in the destination category. Creation uses POST with Discourse's CSRF protection, read-only mode, permission checks, and per-user rate limits.

First posts store the original official text, processed by Discourse's HTML-to-Markdown converter and PrettyText, with upstream mentions kept from triggering local notifications. Interface labels, mod sides, and recognized tags follow the interface language. Dates use Discourse's localized format. First-post title suffixes and field labels follow the site default language and update during sync.

One-click installation requires a Vintage Story client with protocol support, version `1.18.0-rc.1` or later. macOS does not support this protocol. Files without a mod identifier or a valid version offer regular downloads.

Sidekiq checks for due projects every five minutes, using `vsmod_sync_interval_minutes` to determine refresh times. Description or file changes update the first post while preserving revisions and avoiding topic bumps and edit notifications. Counter changes only refresh the snapshot.

**Automatic updates overwrite manual edits to the first post. Put local additions in replies.** Sync respects hidden, deleted, closed, archived, and locked states. Mappings remain after permanent topic deletion.

An official 404 preserves historical content and local replies, marks the source unavailable, and disables detail-view downloads. Network failures preserve the last successful content and schedule a retry in about 15 minutes. Disabling the plugin leaves native first posts with their descriptions, included changelogs, and official page links.

In the Rails console, inspect `DiscourseVsmod::Project` fields including `asset_id`, `api_mod_id`, `topic_id`, `synced_at`, and `last_error`. Manual synchronization uses the official page ID.

```ruby
Jobs.enqueue(:vsmod_sync_project, asset_id: 12034)
```

### Official identifiers

| Field                          | Meaning                 | Use                                   |
| ------------------------------ | ----------------------- | ------------------------------------- |
| `assetid`                      | Project page ID         | Unique card and topic mapping         |
| Numeric `modid`                | API project record ID   | Fetch `/api/mod/:modid`               |
| `modidstrs[]`, file `modidstr` | In-game mod identifiers | Display and one-click installation    |
| `releaseid`                    | Release record ID       | Changelog mapping                     |
| `fileid`                       | File ID                 | Build `/download/<fileid>/<filename>` |

The catalog resolves page IDs to numeric `modid` values, verifies `assetid` in the detail response, and collects in-game identifiers from releases. A distributed lock and unique database indexes prevent concurrent requests from creating duplicate topics.

## Development and checks

The commands below use POSIX shell syntax. Install frontend dependencies and run checks from the plugin directory. Ruby checks require `rubocop-discourse` and Syntax Tree.

```sh
pnpm install --frozen-lockfile
pnpm lint
rubocop
git ls-files -z -- '*.rb' | xargs -0 stree check
```

Run migrations and integration tests from the root of a complete Discourse development installation.

```sh
RAILS_ENV=test LOAD_PLUGINS=1 bundle exec rake db:migrate
LOAD_PLUGINS=1 bundle exec rspec plugins/discourse-vsmod/spec
LOAD_PLUGINS=1 bin/qunit --standalone --target discourse-vsmod
```

Standalone service tests run from the plugin directory and require `rspec`, `webmock`, `activesupport`, `nokogiri`, and a Discourse source checkout.

```sh
VSMOD_STANDALONE=1 DISCOURSE_REFERENCE=/path/to/discourse rspec spec/lib
```

Standalone tests use mocked HTTP requests and Discourse's HTML converter, replacing database dependencies and PrettyText. Permissions, database behavior, first-post sanitization, sync, and frontend integration require a complete Discourse environment for validation.

## Feedback and license

Include your Discourse version, reproduction steps, the relevant official project page, and logs with sensitive information removed when reporting a problem. [Report an issue](https://github.com/vscn-studio/discourse-vsmod/issues)

Authored by HansJack and licensed under GPL-2.0-only. [Full license](LICENSE)
