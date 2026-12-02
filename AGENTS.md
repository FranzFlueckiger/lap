# AGENTS.md

Orientation notes for coding agents working on this repository.

## What this project is

Lap is a local-first photo library desktop app.

- Frontend: Vue 3 (`<script setup>`), Pinia, Vue Router, Tailwind CSS 4 + daisyUI, Leaflet.
- Backend: Rust + Tauri 2. SQLite via `rusqlite`. Face detection/recognition, thumbnails, metadata, RAW/HEIF decoding.
- Packaging: Tauri bundles; Windows uses MSI/NSIS, macOS DMG, Linux AppImage/deb.
- This checkout is a custom branch. See "Custom branch workflow" below before changing build/updater settings.

## Repository layout

- `src-vite/` - frontend workspace (pnpm).
  - `src/views/` - top-level windows: `Home.vue`, `Settings.vue`, `ImageViewer.vue`, `ImageEditor.vue`, `Montage.vue`.
  - `src/components/` - UI. Important: `Content.vue` (main content, query state, grid/filmstrip/map modes), `Location.vue` (Locations sidebar), `Person.vue` (People sidebar), `PhotoMapView.vue` (main photo map), `MapView.vue` (single-photo map in the info panel).
  - `src/common/` - non-UI logic: `api.js` invoke wrappers, `config.js` reactive persisted stores, `icons.js`, `mapProviders.js`, `mapClusters*.js`, i18n setup.
  - `src/stores/` - Pinia stores (`configStore`, `libraryStore`, `uiStore`).
  - `src/locales/` - translation JSON files.
  - `tests/` - Node test scripts (`.mjs`/`.ts`), run per `package.json` scripts.
- `src-tauri/` - Rust backend.
  - `src/main.rs` - Tauri builder and command registration.
  - `src/t_cmds.rs` - `#[tauri::command]` entry points.
  - `src/t_sqlite.rs` - database schema, queries, models (files, persons, faces, locations, tags).
  - `src/t_face.rs`, `src/t_ai.rs`, `src/t_thumbnail*`, `src/t_image.rs` - indexing and media processing.
  - `src/metadata/` - embedded/XMP metadata parsing and writeback.
  - `third_party/` - git submodules (LibRaw, libheif, libde265, libjpeg-turbo).
  - `resources/` - downloaded models and ffmpeg sidecars (not committed).
- `scripts/` - model/ffmpeg downloaders and build helpers.
- `docs/` - VitePress documentation; `docs/guide/release-notes/` has per-version notes.

## Architecture and data flow

1. Vue component calls a wrapper in `src-vite/src/common/api.js`.
2. Wrapper calls `invoke('<command>', { ... })`.
3. Command is registered in `src-tauri/src/main.rs` and implemented in `t_cmds.rs`.
4. Command delegates to a domain module; database access in `t_sqlite.rs`.
5. Results are serialized back to Vue.

Key state:

- `config` and `libConfig` in `src-vite/src/common/config.js` are reactive, persisted app/library state. Sidebar selection lives here (`config.main.sidebarIndex`, `libConfig.location.*`, `libConfig.person.*`, etc.).
- `Content.vue` watches sidebar/config state, builds `currentQueryParams`, and drives the file list, thumbnails, and map.
- Sidebar panels generally mutate `libConfig`; `Content.vue` reacts and loads data. Map view mode is stored in `config.settings.grid.viewMode` (`grid`, `filmstrip`, `map`).
- Cross-window/cross-component messages use Tauri events (`emit`/`listen` from `@tauri-apps/api/event`), not a Vue event bus.

## Build and run

Prerequisites:

- Node.js with a recent 22 LTS (Vite 8 requires >= 20.19 or >= 22.12).
- pnpm 9+.
- Rust stable with edition 2024 support (>= 1.85).
- Tauri CLI 2.x. Either `npm install -g @tauri-apps/cli@2.12.0` or `cargo install tauri-cli --version "^2.0.0" --locked`.
- Windows: MSVC build tools + WebView2, CMake, and NASM on `PATH` (vendored libjpeg-turbo/libheif/libde265 are built from source). The prebuilt ONNX Runtime used by `ort-sys` needs a recent MSVC C++ toolset (VS 2022), even if the older compiler links the rest. macOS: Xcode command line tools. Linux: webkit2gtk 4.1 and related packages.
- Submodules: `git submodule update --init --recursive`.
- Assets: `.\scripts\download_models.ps1` and `.\scripts\download_ffmpeg_sidecar.ps1` on Windows; use the `.sh` versions on macOS/Linux.

Commands:

```powershell
pnpm --dir src-vite install
cargo tauri dev
cargo tauri build
```

Custom build:

```powershell
.\scripts\build-custom.ps1
.\scripts\build-custom.ps1 -Install   # build + replace the installed Lap app
```

Output bundles are under `src-tauri\target\release\bundle\`. `-Install` runs the generated MSI, which upgrades the official install in `C:\Program Files\Lap` while keeping the same `com.julyx10.lap` app-data directory (so existing libraries are untouched).

## Tests and checks

- Frontend build: `pnpm --dir src-vite build`
- Targeted frontend tests: use scripts in `src-vite/package.json`, e.g. `pnpm --dir src-vite test:location`, `test:tags`, `test:searchable`, `test:map` (where present).
- Rust: `cargo test --manifest-path src-tauri/Cargo.toml`
- Rust syntax/type check: `cargo check --manifest-path src-tauri/Cargo.toml`
- Rust formatting: `cargo fmt --manifest-path src-tauri/Cargo.toml -- --check`
- Prefer targeted tests while iterating; a full Tauri/Rust build is slow.

## Conventions

- Use `@/` imports in the frontend.
- Add icons to `src-vite/src/common/icons.js` and import from there.
- Add user-visible strings to `src-vite/src/locales/*.json`; at minimum `en.json`, ideally all locales.
- Match the existing Vue SFC style: `<script setup>`, typed props where practical, Tailwind utility classes.
- Do not commit generated output: `src-vite/dist/`, `src-tauri/target/`, downloaded models/ffmpeg, or local databases.
- Keep custom changes small and isolated so upstream rebases stay manageable.

## Database and query notes

- `QueryParams` is the main file-filter payload. Location filtering uses `locationCc`, `locationDepth`, `locationAdmin1`, `locationName`.
- Map points use `AGpsMapPoint::get_map_points_from_db` (`t_sqlite.rs`), which reuses the normal search query parts.
- People pagination uses `Person::get_page` (`t_sqlite.rs`). Sort values are `0=name asc`, `1=name desc`, `2=count asc`, `3=count desc`.
- Unnamed people are represented by `NULL` or empty `name`; UI displays the localized "Unnamed person" label.
- Rust unit tests that need the DB use `Connection::open_in_memory()` for pure SQL helpers, or `TEST_DB_PATH` + a temporary fixture for functions that call `open_conn()`.

## Custom branch workflow

This branch intentionally carries local features on top of upstream.

1. Sync upstream before starting new work or rebuilding:
   ```powershell
   git fetch origin
   git switch custom
   git rebase origin/main
   ```
2. Rebuild after rebasing. The custom build deliberately disables the in-app updater, so upstream fixes arrive only when you sync and rebuild.
3. Do not install an official update over a custom build; it will replace custom code.
4. Keep custom build/updater changes separate from feature commits to reduce rebase conflicts.

## Gotchas

- Do not change the bundle identifier (`com.julyx10.lap`) for a custom build. It determines the app data directory; changing it would make Lap treat the existing library/database as missing.
- The official updater endpoint lives in `src-tauri/tauri.conf.json`. Custom builds override it via `src-tauri/tauri.custom.conf.json`; keep the official file unchanged.
- This custom build does not add or alter database tables. Keep it that way unless a feature genuinely requires a migration, and never run destructive migrations on user libraries during development.
- `src-tauri/tauri.windows.conf.json` already adds Windows-specific bundle settings; Tauri merges it automatically.
- Model and ffmpeg downloads are large; only run them when a build actually needs those resources.
- `Content.vue` is very large. Search for the relevant state/computed/watch instead of reading the whole file.
- When changing map behavior, remember both `PhotoMapView.vue` (main map) and `MapView.vue` (info panel).
