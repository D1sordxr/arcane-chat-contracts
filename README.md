# awesome-chat-proto

The `awesome-chat` contract: `.proto` schemas with grpc-gateway HTTP annotations.
A Go server and gateway are generated from this single source; a TypeScript client
for the frontend will follow.

Consumers: [awesome-chat-backend](https://github.com/D1sordxr/awesome-chat-backend),
[awesome-chat-frontend](https://github.com/D1sordxr/awesome-chat-frontend).

## Installation

    go get github.com/D1sordxr/awesome-chat-proto

```go
import awesomechatv1 "github.com/D1sordxr/awesome-chat-proto/gen/go/awesomechat/v1"
```

`gen/` is committed, so consumers pull this in as a plain Go module and do not
need buf installed. Only contributors changing the `.proto` files do.

## Layout

    proto/awesomechat/v1/types.proto     shared entities: User, Message, ChatPreview, Voice
    proto/awesomechat/v1/user.proto      UserService: sign-up, sign-in, current user
    proto/awesomechat/v1/chat.proto      ChatService: chats and members
    proto/awesomechat/v1/message.proto   MessageService: sending and reading messages
    gen/go/awesomechat/v1/               generated Go: pb, grpc, gateway
    gen/openapi/awesomechat.swagger.json OpenAPI v2 for the whole HTTP surface

One package, `awesomechat.v1`, split across several files. A package per domain
would introduce import cycles on the shared types and buys nothing at three
services.

## Code generation

    make tools      buf and the four plugins via go install, versions pinned in the Makefile
    make deps       buf dep update, pulls googleapis and protovalidate into buf.lock
    make generate   buf generate + go mod tidy
    make lint       buf lint, the STANDARD set minus FIELD_NOT_REQUIRED
    make breaking   buf breaking against main
    make check      lint + breaking

Plugins are local (`local:` in `buf.gen.yaml`) rather than remote BSR plugins:
generation does not depend on somebody else's registry being up, and it is
reproducible offline once `make tools` has run.

## IDE imports

If your editor flags `Cannot resolve import 'buf/validate/validate.proto'` (or
`google/api/annotations.proto`) while `buf build` succeeds, the contract is fine
and only the editor is confused.

buf resolves dependencies out of its own cache under `~/.cache/buf/...`, where
the path contains the module commit hash from `buf.lock`. No editor can guess
that path, and none of them read `buf.yaml`.

    make ide-deps

unpacks the dependencies into `third_party/` as a normal directory tree. Point
your editor's proto import paths at `proto` and `third_party` — both are stable,
so this is a one-time setup. In GoLand and IntelliJ IDEA that is
Settings → Languages & Frameworks → Protocol Buffers. `third_party/` and `.idea/`
are gitignored and never reach the repository.

Re-run it after `make deps`, and after adding an import that was not exported
before: `buf export` only writes out what is actually imported.

## HTTP surface

| Method | Path | RPC |
|---|---|---|
| POST | `/v1/auth/register` | `UserService.Register` |
| POST | `/v1/auth/login` | `UserService.Login` |
| POST | `/v1/auth/logout` | `UserService.Logout` |
| GET | `/v1/auth/me` | `UserService.GetCurrentUser` |
| GET | `/v1/users` | `UserService.ListUsers` |
| POST | `/v1/chats` | `ChatService.CreateChat` |
| GET | `/v1/chats` | `ChatService.ListChatPreviews` |
| POST | `/v1/chats/{chat_id}/members` | `ChatService.AddMember` |
| POST | `/v1/chats/{chat_id}/messages` | `MessageService.SendMessage` |
| GET | `/v1/chats/{chat_id}/messages` | `MessageService.ListMessages` |
| POST | `/v1/chats/{chat_id}/voice-uploads` | `MessageService.CreateVoiceUpload` |
| POST | `/v1/chats/{chat_id}/voice-messages` | `MessageService.SendVoiceMessage` |

`UserService.ListUserChatIds` is the only RPC without a `google.api.http`
annotation. It is not exposed through the gateway; it is an internal
`ws-server` -> `api` call made during the socket upgrade. The absence of the
annotation *is* the internal/public boundary.

## Authentication

The token travels in the `authorization: Bearer <jwt>` metadata entry. For gRPC
clients that is the only option; the browser keeps using the httpOnly `jwt`
cookie:

- inbound, the gateway installs a `runtime.WithMetadata` annotator: if a `jwt`
  cookie is present, its value is copied into the `authorization` metadata;
- outbound, `Login` and `Logout` are handled by a
  `runtime.WithForwardResponseOption` that sets `Set-Cookie` with httpOnly,
  SameSite and an expiry.

The `token` field in `LoginResponse` stays for non-browser clients. The frontend
ignores it and never keeps the token in JS, so XSS cannot steal a session.

The sender's identity comes from the token only. There is not a single `user_id`
field on any write request in this contract: `SendMessage` knows nothing but
`chat_id`.

## Errors

The server returns gRPC codes and the gateway maps them to HTTP with its default
mapping: `InvalidArgument` -> 400, `Unauthenticated` -> 401, `PermissionDenied`
-> 403, `NotFound` -> 404, `AlreadyExists` -> 409, `Internal` -> 500. The error
body is `google.rpc.Status` — one shape everywhere, instead of scattered
`fiber.Map{"error": ...}`.

## Validation

Two layers, both living in the contract.

`(google.api.field_behavior) = REQUIRED` is documentation. It shows up in the
OpenAPI document as `required`, which is what the TypeScript client is generated
from, so a field is optional-by-default there unless it is marked. It checks
nothing at runtime: proto3 has no `required`, and a zero value is
indistinguishable from an unset one.

`(buf.validate.field)` carries protovalidate rules. There is no code generation
behind it: the rules travel inside the message descriptor and the server reads
them at runtime through reflection. Hence a consequence worth knowing — the
generated Go depends on
`buf.build/gen/go/bufbuild/protovalidate/protocolbuffers/go`, the module that
registers the extension. Without it the rules stay unrecognised bytes in the
descriptor.

Every request field marked `REQUIRED` must also carry a protovalidate rule. One
annotation without the other is a promise with nothing enforcing it. Response
fields carry only `field_behavior`: the server fills them in, and validating your
own output is pointless.

    RegisterRequest.username        3..32 chars, ^[a-zA-Z0-9_]+$
    RegisterRequest.email           email, <= 254
    RegisterRequest.password        >= 8 chars, <= 72 bytes
    LoginRequest.password           >= 1, <= 72 bytes
    *.chat_id, *.user_id            uuid
    CreateChatRequest.name          1..128
    CreateChatRequest.member_ids    <= 100, uuid, no duplicates
    SendMessageRequest.content      1..4096 chars
    *.idempotency_key               uuid
    PageRequest.limit               1..100, zero means "use the default"
    PageRequest.cursor              >= 0
    CreateVoiceUploadRequest        content_type from a fixed list, size_bytes <= 10 MiB
    SendVoiceMessageRequest         object_key <= 512 without `..`, duration 1..300

On `max_bytes: 72` for passwords: bcrypt refuses to hash more than 72 bytes.
Without the rule that is a 500 on sign-up instead of a 400.

On `ignore: IGNORE_IF_ZERO_VALUE` for `PageRequest.limit`: zero means "the client
did not say", and the server substitutes its own default. Without `ignore`, an
empty `PageRequest` would fail `gte: 1`.

`idempotency_key` is required on purpose. Sends go through an outbox, and the key
is the only thing separating a retry after a timeout from a genuine second
message. Making it optional would mean the server generates it, and then a client
retry creates a duplicate.

`FIELD_NOT_REQUIRED` is listed under `except` in `buf.yaml`: the rule forbids
`field_behavior = REQUIRED` outright, and this contract is built on it.

### Enabling it on the server

Rules enforce nothing until something reads them. The hook is one interceptor for
the whole server:

```go
validator, err := protovalidate.New()
grpc.NewServer(grpc.ChainUnaryInterceptor(
    protovalidatemw.UnaryServerInterceptor(validator),
))
```

`protovalidate` is `buf.build/go/protovalidate`; `protovalidatemw` is
`github.com/grpc-ecosystem/go-grpc-middleware/v2/interceptors/protovalidate`. The
interceptor returns `InvalidArgument`, which the gateway turns into a 400 with a
`google.rpc.Status` body. After that there should be no hand-written field checks
left in the handlers: they drift away from the contract on the first change.

## Pagination

`PageRequest`/`PageResponse`, with the cursor on `message_id` (`BIGINT IDENTITY`,
monotonic). Offset is deliberately kept out of the contract: on deep pages it
makes Postgres read and discard everything before the offset, and an insert
between two requests shifts the window.

## Compatibility

`buf breaking` with the `WIRE_JSON` set, against `main`. Field numbers are never
reused, and removed ones are marked `reserved`. A breaking change means a new
`awesomechat.v2` package, not an edit to `v1`.

The check exists because protobuf breaks silently. The wire format stores field
numbers and wire types, never names or declared types, so turning
`string content = 5` into a message field decodes without an error on an older
peer — it just yields garbage. This is a contract repository consumed by
independently deployed services, so versions drift by design: during a rolling
deploy old and new pods coexist, and a browser cannot be forced to reload.

`WIRE_JSON` is the deliberate middle ground. The stricter `FILE` set would also
forbid renames that break compilation of the generated code — but that failure is
loud and immediate. `WIRE_JSON` forbids the changes that compile, run, and
corrupt data. `JSON` is in there for the gateway: a rename leaves the wire format
alone but changes the JSON key and the OpenAPI document, breaking the frontend at
runtime.

It is a floor, not a guarantee: it checks shape, not meaning. Tightening
`lte: 100` to `lte: 50` passes and still breaks clients.

`make breaking` compares the current branch against `main`, so it does nothing
useful while you are on `main` itself. It earns its keep as a required check on
pull requests — see `.github/workflows/buf.yml`.

## Deliberately not in the contract

- Websockets. The upgrade and the fan-out are not RPCs; `ws-server` stays a
  websocket server and talks to `api` as a gRPC client.
- `/healthz`, `/readyz` and metrics. The server mounts those on the gateway mux
  itself; they do not belong to the contract and should not require generation.
- pprof. Bound to a separate port that is not exposed through the Ingress.

## License

MIT, see [LICENSE](LICENSE).
