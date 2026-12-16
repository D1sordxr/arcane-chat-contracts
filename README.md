# Arcane Chat Contracts

> Centralized gRPC & gRPC-Gateway contract repository for the [Arcane Chat](https://github.com/D1sordxr/arcane-chat-backend) ecosystem.

[![Buf Lint & Breaking Check](https://github.com/D1sordxr/arcane-chat-contracts/actions/workflows/buf.yml/badge.svg)](https://github.com/D1sordxr/arcane-chat-contracts/actions)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

## Overview

This repository defines the single source of truth for the Arcane Chat API. It uses **Protocol Buffers** to generate:
- **Go** gRPC server stubs and `grpc-gateway` HTTP handlers.
- **OpenAPI v2** specification (`swagger.json`) for frontend client generation.

**Consumers:** [Backend](https://github.com/D1sordxr/arcane-chat-backend) | [Frontend](https://github.com/D1sordxr/arcane-chat-frontend)

## API Surface

| Method | Path | RPC | Description |
|---|---|---|---|
| POST | `/v1/auth/register` | `UserService.Register` | User sign-up |
| POST | `/v1/auth/login` | `UserService.Login` | User sign-in (sets httpOnly cookie) |
| POST | `/v1/auth/logout` | `UserService.Logout` | Clear session |
| GET | `/v1/auth/me` | `UserService.GetCurrentUser` | Get current session user |
| GET | `/v1/users` | `UserService.ListUsers` | List system users |
| POST | `/v1/chats` | `ChatService.CreateChat` | Create group/direct chat |
| GET | `/v1/chats` | `ChatService.ListChatPreviews` | List user chat previews |
| POST | `/v1/chats/{chat_id}/members` | `ChatService.AddMember` | Add member to chat |
| POST | `/v1/chats/{chat_id}/messages` | `MessageService.SendMessage` | Send text message (Idempotent) |
| GET | `/v1/chats/{chat_id}/messages` | `MessageService.ListMessages` | Cursor-based message pagination |
| POST | `/v1/chats/{chat_id}/voice-uploads` | `MessageService.CreateVoiceUpload` | Presigned voice upload metadata |
| POST | `/v1/chats/{chat_id}/voice-messages` | `MessageService.SendVoiceMessage` | Send finalized voice message |

*(Note: `UserService.ListUserChatIds` is unannotated and reserved exclusively for internal WebSocket-to-API service-to-service communication).*

## Key Architectural Decisions

### 1. Zero-Trust Validation (`protovalidate`)
* Field constraints (`min_len`, `pattern`, `uuid`, etc.) are declared directly inside the `.proto` schemas using `buf.validate`.
* Enforced on the server-side via a single global gRPC unary interceptor, returning standard `google.rpc.Status` (`InvalidArgument` -> HTTP 400).

### 2. Secure Cookie-Based Auth & Gateway Integration
* **Browsers:** Uses httpOnly `jwt` cookies. The `grpc-gateway` transparently injects cookies into gRPC `authorization: Bearer` metadata via custom interceptors.
* **Non-browser clients:** Standard `Authorization` header support.
* **Security:** Handlers are completely stateless regarding user identity; all write requests rely solely on the token context (`chat_id`-centric design).

### 3. Cursor-Based Pagination
* Replaced offset-based pagination with monotonic `message_id` cursors to prevent performance degradation on deep pages and window-shift anomalies during concurrent inserts.

### 4. Strict CI/CD Contracts (`Buf`)
* **Breaking Change Protection:** `buf breaking` runs on every PR using the `WIRE_JSON` set to prevent silent client-server drift during rolling deployments.
* **Offline Reproducibility:** Local generation plugins (`buf.gen.yaml`) eliminate reliance on external BSR registries.

## Usage (Go Consumers)

Pull the pre-generated Go module directly:

```go
import arcanechatv1 "github.com/D1sordxr/arcane-chat-contracts/gen/go/arcanechat/v1"