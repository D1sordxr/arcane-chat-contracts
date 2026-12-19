# Arcane Chat — Contracts

[English](README.md) · Русский

> Единый источник правды для API **Arcane Chat**: `proto3`-схемы с аннотациями `google.api.http` и правилами `protovalidate`, из которых через Buf генерируются Go gRPC-стабы, HTTP-хендлеры `grpc-gateway` и объединённая спецификация OpenAPI v2.

![Go](https://img.shields.io/badge/Go%201.27-00ADD8?style=flat-square&logo=go&logoColor=white)
![Buf](https://img.shields.io/badge/Buf%201.58-161EDE?style=flat-square&logo=buf&logoColor=white)
![gRPC](https://img.shields.io/badge/gRPC%20+%20Gateway%20v2-244c5a?style=flat-square&logo=grpc&logoColor=white)
![OpenAPI](https://img.shields.io/badge/OpenAPI%20v2-499B24?style=flat-square&logo=swagger&logoColor=white)

Часть экосистемы **Arcane Chat**: [Cluster](https://github.com/D1sordxr/arcane-cluster) · **Contracts** · [Backend](https://github.com/D1sordxr/arcane-chat-backend) · [Frontend](https://github.com/D1sordxr/arcane-chat-frontend) · [Deploy](https://github.com/D1sordxr/arcane-chat-deploy)

## Обзор

Репозиторий описывает пакет `arcanechat.v1` и коммитит сгенерированные артефакты, чтобы потребителям не требовался `buf` для сборки:

- **Go**: protobuf-сообщения, gRPC-стабы клиента/сервера (`require_unimplemented_servers=false`) и HTTP-хендлеры `grpc-gateway` v2 в [gen/go/arcanechat/v1](gen/go/arcanechat/v1).
- **OpenAPI v2**: объединённая спецификация (`arcanechat.swagger.json`, с `json_names_for_fields=true`) в [gen/openapi](gen/openapi).

Основной потребитель — [arcane-chat-backend](https://github.com/D1sordxr/arcane-chat-backend) (зафиксирован на теге `v0.2.0`). [arcane-chat-frontend](https://github.com/D1sordxr/arcane-chat-frontend) работает с тем же HTTP-контрактом (сейчас используются вручную описанные TypeScript-типы).

## Поверхность API

| Метод | Путь | RPC | Описание |
|---|---|---|---|
| `POST` | `/v1/auth/register` | `UserService.Register` | Регистрация пользователя |
| `POST` | `/v1/auth/login` | `UserService.Login` | Вход (gateway выставляет `HttpOnly` cookie) |
| `POST` | `/v1/auth/logout` | `UserService.Logout` | Завершение сессии |
| `GET` | `/v1/auth/me` | `UserService.GetCurrentUser` | Текущий пользователь сессии |
| `GET` | `/v1/users` | `UserService.ListUsers` | Список пользователей (курсорная пагинация) |
| `POST` | `/v1/chats` | `ChatService.CreateChat` | Создание чата |
| `GET` | `/v1/chats` | `ChatService.ListChatPreviews` | Список превью чатов пользователя |
| `POST` | `/v1/chats/{chat_id}/members` | `ChatService.AddMember` | Добавление участника в чат |
| `POST` | `/v1/chats/{chat_id}/messages` | `MessageService.SendMessage` | Отправка текста (идемпотентно через `idempotency_key`) |
| `GET` | `/v1/chats/{chat_id}/messages` | `MessageService.ListMessages` | История сообщений (курсорная пагинация) |
| `POST` | `/v1/chats/{chat_id}/voice-uploads` | `MessageService.CreateVoiceUpload` | Presigned URL для загрузки голосового (`audio/wav`, `webm`, `ogg`, `mpeg`, до 10 MiB) |
| `POST` | `/v1/chats/{chat_id}/voice-messages` | `MessageService.SendVoiceMessage` | Финализация голосового сообщения (идемпотентно через `idempotency_key`) |

`UserService.ListUserChatIds` не имеет HTTP-аннотации и зарезервирован строго для внутренних gRPC-вызовов `ws-server` → `api`.

## Ключевые решения

- **Валидация на уровне схемы (`protovalidate`).** Ограничения (`min_len`, `pattern`, `uuid`, `email`, CEL-правила вроде запрета `..` в `object_key`) задаются прямо в `.proto` через `buf.validate` и проверяются одним gRPC unary-интерсептором на backend.
- **Идентичность только из токена.** Записывающие запросы не передают `user_id`. Браузеры используют `HttpOnly` cookie `jwt`, которую gateway перекладывает в метаданные `authorization: Bearer`; остальные клиенты могут передавать заголовок `Authorization` напрямую.
- **Идемпотентная запись.** И `SendMessage`, и `SendVoiceMessage` требуют клиентский UUID `idempotency_key`.
- **Курсорная пагинация.** `PageRequest` / `PageResponse` используют монотонные курсоры `int64` (`limit` 1–100) вместо offset, чтобы избежать деградации на глубоких страницах и сдвигов окна при конкурентных вставках.
- **Локальные плагины генерации.** [buf.gen.yaml](buf.gen.yaml) использует `local`-плагины, устанавливаемые через `make tools`, вместо удалённого запуска плагинов в BSR. Внешние proto-зависимости (`googleapis`, `protovalidate`) прибиты в [buf.lock](buf.lock).
- **Линт и защита от ломающих изменений.** [buf.yaml](buf.yaml) использует Buf v2 с набором `STANDARD` (кроме `FIELD_NOT_REQUIRED`) и проверкой `WIRE_JSON`, чтобы исключить скрытый рассинхрон клиента и сервера.

## Использование

Подключите предсгенерированный Go-пакет напрямую:

```go
import arcanechatv1 "github.com/D1sordxr/arcane-chat-contracts/gen/go/arcanechat/v1"
```

## Команды

```bash
make tools      # установка прибитых версий buf и protoc-gen-* через go install
make deps       # обновление зависимостей в buf.lock
make ide-deps   # распаковка внешних proto-зависимостей в third_party/ (в .gitignore) для IDE
make lint       # buf lint
make breaking   # buf breaking --against '.git#branch=main'
make generate   # buf generate && go mod tidy
make check      # lint + breaking
make clean      # удаление gen/ и third_party/
```

## CI

[buf.yml](.github/workflows/buf.yml) запускается на push и pull request в `main` (Buf CLI `1.58.0`):

- `lint` — `buf lint` и `buf build`.
- `breaking` (только PR) — `buf breaking --against ".git#ref=origin/main"`.
- `generated-up-to-date` — ставит `make tools`, выполняет `buf generate` и проверяет, что в `gen/` нет незакоммиченных изменений.

## Структура

```text
.github/workflows/
  buf.yml                  # линт, проверка breaking-изменений, актуальность gen/
proto/arcanechat/v1/
  types.proto              # общие enum и сообщения (User, Participant, Message, Voice, Page*)
  user.proto               # UserService
  chat.proto               # ChatService
  message.proto            # MessageService
gen/
  go/arcanechat/v1/        # сгенерированные *.pb.go, *_grpc.pb.go, *.pb.gw.go
  openapi/                 # объединённый arcanechat.swagger.json
buf.yaml                   # конфиг Buf v2 (lint и breaking)
buf.gen.yaml               # локальный пайплайн кодогенерации
buf.lock                   # прибитые зависимости модулей BSR
Makefile                   # установка инструментов и цели генерации
go.mod                     # Go-модуль (go 1.27)
```

## Лицензия

MIT, см. [LICENSE](LICENSE).
