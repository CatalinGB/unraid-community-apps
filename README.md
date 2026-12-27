# Norish AIO for Unraid

A single-container, all-in-one **Norish** template for Unraid 7.x. It bundles the four services from the upstream Compose stack, each taken from its official upstream image, so you do not need Docker Compose or separate database, cache and browser containers:

| Service | Official image | Purpose |
| --- | --- | --- |
| Norish | `norishapp/norish:latest` | Recipe manager web app |
| PostgreSQL 17 | `postgres:17-alpine` | Norish database |
| Valkey 9 | `valkey/valkey:9-alpine` | Queues and real-time state; includes Lua scripting |
| Obscura | `norishapp/obscura:0.2.7-norish.1` | Headless browser that renders recipe pages |

The official `valkey/valkey:9-alpine` image is the Alpine (musl) variant of `valkey/valkey:9`; it matches the Alpine runtime of the PostgreSQL and Norish images, and the build verifies that its built-in Lua engine can run `EVAL` before publishing.

The services are supervised inside the container by s6-overlay. Only the Norish web port (3000 by default) is published; PostgreSQL, Valkey and Obscura listen on loopback only.

## Requirements

- Unraid 7.0 or newer (classic Docker template, no Compose).
- Three required secrets/settings before first start:
  - `AUTH_URL`: the exact URL you use to open Norish, for example `http://192.168.1.10:3000`.
  - `OBSCURA_CDP_TOKEN`: at least 32 characters. Generate with `openssl rand -hex 32`.
  - `POSTGRES_PASSWORD`: any non-empty value. Generate with `openssl rand -hex 24`.
- Optional: `MASTER_KEY`, `TRUSTED_ORIGINS`, custom `PUID`/`PGID`.

## Installation

The template is published at:

`https://raw.githubusercontent.com/CatalinGB/unraid-community-apps/main/templates/norish-aio.xml`

Once the repository is listed in Community Applications, search for **Norish AIO** and install it. To add the template before then, add the template repository or install it from the template URL in Unraid.

Defaults:

- **WebUI Port**: `3000`
- **Appdata Path**: `/mnt/user/appdata/norish-aio`
- **PUID / PGID**: `99` / `100`

## Configuration

| Field | Required | Notes |
| --- | --- | --- |
| WebUI Port | Yes | Host port mapped to Norish's port 3000. If changed, update `AUTH_URL` to include the same port. |
| Appdata Path | Yes | Maps to `/config`. Holds PostgreSQL, Valkey, Norish uploads/settings and Obscura data. Use a unique folder. |
| AUTH_URL | Yes | Exact browser URL for Norish, including scheme, host/IP and port, with no path or trailing slash. Norish redirects sign-in to this URL, so a mismatch breaks login. |
| OBSCURA_CDP_TOKEN | Yes | Shared secret for Norish and Obscura, at least 32 characters. Generate with `openssl rand -hex 32`. |
| POSTGRES_PASSWORD | Yes | Password for the internal PostgreSQL `postgres` user and `norish` database. Generate with `openssl rand -hex 24`. |
| MASTER_KEY | No | Advanced. Pins Norish's encryption key. Must be standard base64 decoding to at least 24 bytes, e.g. `openssl rand -base64 32`. Leave blank to let Norish generate and store one in appdata. |
| TRUSTED_ORIGINS | No | Advanced. Comma-separated extra origins, e.g. `http://192.168.1.10:3000,https://recipes.example.com`. |
| PUID / PGID | No | Advanced. Owner of Norish uploads and runtime user for Norish and Obscura. Defaults match Unraid's `nobody`/`users`. |

### AUTH_URL examples

- Direct LAN access on the default port: `http://192.168.1.10:3000`
- Direct LAN access with a custom WebUI port: `http://192.168.1.10:3123`
- Reverse proxy with HTTPS: `https://recipes.example.com`

`AUTH_URL` is a regular template field, so Unraid does not substitute `[IP]` or `[PORT:n]` inside it. Enter the real address yourself. Do not include a path, query string, credentials or trailing slash. A subpath deployment is not supported by the upstream app build.

## First start

Open the `AUTH_URL` address and create the first administrator account. Password sign-in is enabled by default when no other auth provider is configured; additional providers (OIDC, GitHub, Google) can be configured later under Norish's admin settings.

The first start initializes PostgreSQL and seeds the Norish database, so give it a minute before assuming something is wrong.

## How it works

- s6-overlay starts PostgreSQL, Valkey and Obscura first, then waits for PostgreSQL and verifies the password before starting Norish. Each service is supervised and restarted if it exits.
- Only container port `3000` is exposed to the host. PostgreSQL `5432`, Valkey `6379` and Obscura `9222` bind to `127.0.0.1` inside the container and are never published.
- `POSTGRES_PASSWORD` is applied during first database initialization. If you change it in the template later, the container updates the `postgres` role password on the next start through the local socket, so Norish keeps working without manual SQL.
- `MASTER_KEY`: when blank, Norish creates `/config/norish/uploads/.norish/master-key.json`. When set, the environment variable pins the key and the generated key file is ignored. Keep a pinned key safe and unchanged; changing or removing it can make encrypted data unreadable. `openssl rand -base64 32` produces a compatible key.
- Obscura runs with `--stealth` for rendering JavaScript-heavy recipe pages. It deliberately blocks private-network targets by default. Do not add `--allow-private-network`; Norish only needs Obscura to reach public recipe sites.
- PUID/PGID apply to Norish and Obscura and their data under `/config/norish` and `/config/obscura`. PostgreSQL runs as its own `postgres` account and Valkey as `valkey`, owning their own subfolders, so changing PUID/PGID does not disturb the database.

### Appdata layout

```
/config/postgres                          PostgreSQL 17 data
/config/valkey                            Valkey RDB snapshots
/config/obscura                           Obscura storage
/config/norish/uploads                    Uploaded recipe images and files
/config/norish/uploads/.norish/           Generated master key (when MASTER_KEY is blank)
/config/norish/{tmp,.cache,.config}       Runtime scratch, Next.js cache, config
```

### Reverse proxy

Point your proxy at `http://<Unraid-IP>:3000` and make sure WebSocket upgrades work (Norish serves its tRPC WebSocket at `/trpc`). Set `AUTH_URL` to the public URL, including `https://`. If you also open Norish via its LAN address, add that origin to `TRUSTED_ORIGINS`. Do not proxy under a subpath.

### Changing ports

If you change the **WebUI Port**, update `AUTH_URL` to the new host port and restart/recreate the container. For example, host port `3123` needs `AUTH_URL=http://192.168.1.10:3123`.

## Updating

The image is built for `linux/amd64` and `linux/arm64` by the GitHub Actions workflow in this repository and published as `ghcr.io/catalingb/norish-aio:latest`. It is rebuilt when the image files change and weekly on a schedule so it picks up upstream Norish, PostgreSQL 17 and Alpine updates. Update the container in Unraid's Docker tab as usual.

## Backup

Stop the container, then copy the appdata folder (`/mnt/user/appdata/norish-aio` by default). That folder contains the PostgreSQL database, Norish uploads, the generated master key file and other state. If you set `MASTER_KEY`, back it up separately from the appdata copy; it is required to decrypt secrets stored in the database.

## Support

Report template or image problems at:

https://github.com/CatalinGB/unraid-community-apps/issues

Include your Unraid version, the container logs, whether you use a reverse proxy, and the image digest. Never post passwords, `OBSCURA_CDP_TOKEN`, `MASTER_KEY` or appdata contents.

## Licenses and credits

- Norish is licensed under AGPL-3.0-or-later: https://github.com/norish-recipes/norish
- Obscura is licensed under Apache-2.0; its license and credits are also included in the image under `/licenses/obscura/`.
- PostgreSQL, Valkey, Node.js, Alpine Linux packages and s6-overlay retain their respective licenses.
- The Unraid template, repository glue and image packaging in this repository are licensed under the MIT License (see `LICENSE`).
