# Arcane Chat — Contracts

English · [Русский](README.ru.md)

> Single source of truth for the Arcane Chat API: `proto3` definitions with `google.api.http` annotations and `protovalidate` rules, generating Go gRPC stubs, `grpc-gateway` HTTP handlers, and a merged OpenAPI v2 specification with Buf.

![Go](https://img.shields.io/badge/Go%201.27-00ADD8?style=flat-square&logo=go&logoColor=white)
![Buf](https://img.shields.io/badge/Buf%201.58-161EDE?style=flat-square&logo=buf&logoColor=white)
![gRPC](https://img.shields.io/badge/gRPC%20+%20Gateway%20v2-244c5a?style=flat-square&logo=grpc&logoColor=white)
![OpenAPI](https://img.shields.io/badge/OpenAPI%20v2-499B24?style=flat-square&logo=swagger&logoColor=white)

Part of the **Arcane Chat** ecosystem: [Cluster](https://github.com/D1sordxr/arcane-cluster) · **Contracts** · [Backend](https://github.com/D1sordxr/arcane-chat-backend) · [Frontend](https://github.com/D1sordxr/arcane-chat-frontend) · [Deploy](https://github.com/D1sordxr/arcane-chat-deploy)

## Overview

This repository defines the `arcanechat.v1` package and commits generated artifacts directly so consumers do not need to run `buf` to build:

- **Go** protobuf messages, gRPC server/client stubs (`require_unimplemented_servers=false`), and `grpc-gateway` v2 HTTP handlers in [gen/go/arcanechat/v1](gen/go/arcanechat/v1).
- **OpenAPI v2** merged specification (`arcanechat.swagger.json`, with `json_names_for_fields=true`) in [gen/openapi](gen/openapi).

Primary consumer is [arcane-chat-backend](https://github.com/D1sordxr/arcane-chat-backend) (pinned to module tag `v0.2.0`). [arcane-chat-frontend](https://github.com/D1sordxr/arcane-chat-frontend) follows the same HTTP contract (currently using hand-written TypeScript types).

## API surface

| Method | Path | RPC | Description |
|---|---|---|---|
| `POST` | `/v1/auth/register` | `UserService.Register` | User sign-up |
| `POST` | `/v1/auth/login` | `UserService.Login` | User sign-in (gateway sets `HttpOnly` cookie) |
| `POST` | `/v1/auth/logout` | `UserService.Logout` | Clear session |
| `GET` | `/v1/auth/me` | `UserService.GetCurrentUser` | Get current session user |
| `GET` | `/v1/users` | `UserService.ListUsers` | List users (cursor-paginated) |
| `POST` | `/v1/chats` | `ChatService.CreateChat` | Create chat |
| `GET` | `/v1/chats` | `ChatService.ListChatPreviews` | List user chat previews |
| `POST` | `/v1/chats/{chat_id}/members` | `ChatService.AddMember` | Add member to chat |
| `POST` | `/v1/chats/{chat_id}/messages` | `MessageService.SendMessage` | Send text message (idempotent via `idempotency_key`) |
| `GET` | `/v1/chats/{chat_id}/messages` | `MessageService.ListMessages` | List messages (cursor-paginated) |
| `POST` | `/v1/chats/{chat_id}/voice-uploads` | `MessageService.CreateVoiceUpload` | Request presigned voice upload URL (`audio/wav`, `webm`, `ogg`, `mpeg`, up to 10 MiB) |
| `POST` | `/v1/chats/{chat_id}/voice-messages` | `MessageService.SendVoiceMessage` | Finalize voice message (idempotent via `idempotency_key`) |

`UserService.ListUserChatIds` has no HTTP annotation and is reserved strictly for internal `ws-server` → `api` gRPC calls.

## Key decisions

- **Schema-level validation (`protovalidate`).** Constraints (`min_len`, `pattern`, `uuid`, `email`, CEL rules such as rejecting `..` in `object_key`) live directly in `.proto` files via `buf.validate`. The backend enforces them in a single gRPC unary interceptor.
- **Identity from token context.** Write requests never pass `user_id`. Browsers use an `HttpOnly` `jwt` cookie mapped to `authorization: Bearer` metadata by the gateway; non-browser clients can pass `Authorization` directly.
- **Idempotent writes.** Both `SendMessage` and `SendVoiceMessage` require a client-generated UUID `idempotency_key`.
- **Cursor pagination.** `PageRequest` / `PageResponse` use monotonic `int64` cursors (`limit` 1–100) instead of offsets to avoid deep-page scans and window shifts on concurrent inserts.
- **Local generation plugins.** [buf.gen.yaml](buf.gen.yaml) uses `local` plugins installed via `make tools` instead of remote BSR plugin execution. External proto dependencies (`googleapis`, `protovalidate`) remain pinned in [buf.lock](buf.lock).
- **Buf lint and breaking checks.** [buf.yaml](buf.yaml) uses Buf v2 with `STANDARD` lint rules (except `FIELD_NOT_REQUIRED`) and `WIRE_JSON` breaking-change rules to prevent silent client-server drift.

## Usage

Import the pre-generated Go package directly:

```go
import arcanechatv1 "github.com/D1sordxr/arcane-chat-contracts/gen/go/arcanechat/v1"
```

## Commands

```bash
make tools      # install pinned buf and protoc-gen-* plugins via go install
make deps       # update buf.lock dependencies
make ide-deps   # export external proto deps into third_party/ (gitignored) for IDE resolution
make lint       # buf lint
make breaking   # buf breaking --against '.git#branch=main'
make generate   # buf generate && go mod tidy
make check      # lint + breaking
make clean      # remove gen/ and third_party/
```

## CI

[buf.yml](.github/workflows/buf.yml) runs on pushes and pull requests to `main` (Buf CLI `1.58.0`):

- `lint` — `buf lint` and `buf build`.
- `breaking` (PRs only) — `buf breaking --against ".git#ref=origin/main"`.
- `generated-up-to-date` — installs `make tools`, runs `buf generate`, and verifies `gen/` has no uncommitted diffs.

## Repository layout

```text
.github/workflows/
  buf.yml                  # lint, breaking check, generated-code freshness check
proto/arcanechat/v1/
  types.proto              # shared enums and messages (User, Participant, Message, Voice, Page*)
  user.proto               # UserService
  chat.proto               # ChatService
  message.proto            # MessageService
gen/
  go/arcanechat/v1/        # generated *.pb.go, *_grpc.pb.go, *.pb.gw.go
  openapi/                 # merged arcanechat.swagger.json
buf.yaml                   # Buf v2 lint & breaking config
buf.gen.yaml               # local codegen pipeline
buf.lock                   # pinned BSR module dependencies
Makefile                   # tool installation and codegen targets
go.mod                     # Go module (go 1.27)
```

## License

MIT, see [LICENSE](LICENSE).
