BUF_VERSION            ?= v1.58.0
PROTOC_GEN_GO_VERSION  ?= v1.36.10
GRPC_GO_VERSION        ?= v1.5.1
GATEWAY_VERSION        ?= v2.28.0
IDE_DEPS_DIR           ?= third_party

.PHONY: tools deps ide-deps lint breaking generate check clean

tools:
	go install github.com/bufbuild/buf/cmd/buf@$(BUF_VERSION)
	go install google.golang.org/protobuf/cmd/protoc-gen-go@$(PROTOC_GEN_GO_VERSION)
	go install google.golang.org/grpc/cmd/protoc-gen-go-grpc@$(GRPC_GO_VERSION)
	go install github.com/grpc-ecosystem/grpc-gateway/v2/protoc-gen-grpc-gateway@$(GATEWAY_VERSION)
	go install github.com/grpc-ecosystem/grpc-gateway/v2/protoc-gen-openapiv2@$(GATEWAY_VERSION)

deps:
	buf dep update

# Unpacks the buf module cache into $(IDE_DEPS_DIR) so editors can resolve
# buf/validate/*.proto and google/api/*.proto. Nothing in the build needs this.
# Our own files are dropped from the export: leaving them would let the editor
# resolve every proto twice and report duplicate definitions.
ide-deps:
	rm -rf $(IDE_DEPS_DIR)
	buf export . -o $(IDE_DEPS_DIR)
	@for dir in proto/*/; do rm -rf "$(IDE_DEPS_DIR)/$$(basename $$dir)"; done

lint:
	buf lint

breaking:
	buf breaking --against '.git#branch=main'

generate:
	buf generate
	go mod tidy

check: lint breaking

clean:
	rm -rf gen $(IDE_DEPS_DIR)
