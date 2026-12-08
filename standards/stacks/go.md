# Stack: Go

These are the defaults for every Go project. They apply in addition to `core.md` and the project type and topic documents the project spec lists. A project departs from them only through a deviation recorded in its project spec.

Go fits code that ships as a single static binary: local tools that run on the host, and services that need little more than the standard library. The standard library covers most needs, so the default stack is small.

This document is provisional. The standards began with Python, and Go draws the line between the standard library and third-party packages differently. Some defaults below are open questions, listed at the end, to be settled during the first Go project (bt). Until then, a project records its choice for each of them in its project spec.

## Default stack

| Concern | Default | Notes |
| --- | --- | --- |
| Go | Latest stable release, at least 1.26 | The `go` line in `go.mod` is the minimum. The `toolchain` line pins the exact release |
| Modules | Go modules | A committed `go.sum`. CI fails if `go mod tidy` would change anything |
| Format | gofmt and goimports | Run as golangci-lint formatters |
| Lint | golangci-lint v2 | Exact version pinned. See Lint rules |
| Import rules | depguard and forbidigo, through golangci-lint | See Import rules |
| Tests | `go test` with the race detector | Table-driven example tests, no assertion library |
| Properties | rapid (`pgregory.net/rapid`) | Including state machine tests against reference models |
| Fuzzing | Native `go test -fuzz` | Every parser of untrusted input, see Testing |
| Mutation testing | Candidate: gremlins | Scoped to `internal/core`. Open question 1 |
| Git hooks | pre-commit | Runs the fast checks before each commit, see `core.md` and Pre-commit hooks |
| Secret scanning | betterleaks | As in `core.md` |
| Vulnerability audit | govulncheck | Runs in CI |
| Dependency updates | Dependabot | Weekly PRs for `gomod`, reviewed like any other change |
| Cryptography | The standard library, then `golang.org/x/crypto` | See Cryptography and randomness |
| CLI | Candidate: the standard `flag` package | Open question 3 |
| HTTP client | `net/http` | Only in `internal/client`, with explicit timeouts |
| Logging | `log/slog` | The project type decides the destination and format |
| SQLite | `modernc.org/sqlite` through `database/sql` | Pure Go, so builds stay CGO-free |
| Migrations | Numbered SQL files | How they are applied is open question 2 |
| Builds | `CGO_ENABLED=0`, `-trimpath` | One static binary per entry point |
| Container | Docker, multi-stage, distroless static base | Services only, see Container image |
| Configuration | As the project type says | Parsed once at startup into a settings struct |

## Dependencies

The standard library comes first. These rules come before any tool choice above.

- **No dependency for simple functionality.** If the code would be a few dozen lines, write it: argument parsing, retries with backoff, small parsers, ID formatting.
- **A new runtime dependency needs a reason in the project spec**: what it does that would be costly or risky to write, and what it pulls in. The test and lint tools in the table above need none.
- **No CGO.** Builds use `CGO_ENABLED=0`, so every binary is static and cross-compiles. A dependency that needs CGO is a recorded deviation. The race detector needs CGO, so tests run with it on in CI and locally, but the shipped binary never does.
- **Dev tools are pinned in a separate `tools/go.mod`** and run with `go tool -modfile=tools/go.mod <tool>`, so their dependencies never change the versions the app builds with. golangci-lint is the exception: its maintainers advise against building it with `go install`, so the Makefile downloads the pinned release binary into `bin/`. Confirm both at project setup.
- **The change report lists every new or upgraded module**, as `core.md` requires. A reviewer treats a new runtime dependency as at least T2.
- **`go.sum` is verified.** CI runs `go mod verify` and `go mod tidy -diff`.

## Layout

```text
PROJECT_SPEC.md
README.md
CLAUDE.md
go.mod               go and toolchain lines
go.sum
tools/go.mod         pinned dev tools
Makefile             check, test, fuzz, mutate, docs, build, tools
.golangci.yml
.pre-commit-config.yaml
.betterleaks.toml
agent-scratchpad/
docs/                interface docs, only when the project spec lists consumers
  cli.md
cmd/<app>/
  main.go            composition root: read config, build clients and repos, hand them to services, run the entry point
internal/
  core/              pure domain logic: types, rules, state transitions
    types.go
    errors.go
    <feature>.go
  service/           one function per use case: load, call core, persist
  repo/              SQLite repositories: plain SQL in, domain types out
  client/            external service clients
  entry/             CLI commands or HTTP handlers
  db/                connection and transaction helpers, migration runner
    migrations/      0001_init.sql, 0002_....sql
  config/            settings struct and its parser
  testgen/           rapid generators that build domain types, imported only by tests
  testmodel/         reference models, imported only by tests
```

Tests sit beside the code they test, as Go expects. Fixtures, golden files, and fuzz corpora live in each package's `testdata/` directory.

## Lint rules

```yaml
# .golangci.yml
version: "2"
linters:
  default: standard        # errcheck, govet, ineffassign, staticcheck, unused
  enable:
    - bodyclose
    - depguard
    - errorlint
    - exhaustive
    - forbidigo
    - gochecknoglobals
    - gochecknoinits
    - gosec
    - noctx
    - nolintlint
  settings:
    exhaustive:
      default-signifies-exhaustive: false
    nolintlint:
      require-explanation: true
      require-specific: true
    # depguard and forbidigo: see Import rules
  exclusions:
    generated: strict
    rules:
      - path-except: internal/core/
        linters: [forbidigo, gochecknoglobals]
formatters:
  enable: [gofmt, goimports]
```

These rules matter most, because they catch silent failures, and must stay on:

- **errcheck.** No unchecked error, including `Close` on a file opened for writing, where the error reports lost data. The `std-error-handling` exclusion preset stays off.
- **errorlint.** Errors are compared with `errors.Is` and `errors.As` and wrapped with `%w`.
- **exhaustive.** Every `switch` over an enum type handles every value. A `default` case does not count as handling them.
- **gosec.** Including G404, which flags `math/rand` where security matters.
- **nolintlint.** A `//nolint` directive names its linter and gives a reason. Blanket directives fail the check.
- **gochecknoinits.** No `init` functions anywhere. Setup happens in `main` and is passed down.

## Import rules

Dependencies point inward. depguard enforces this table, one rule per row:

| From | May import |
| --- | --- |
| `cmd/<app>` | everything in `internal` |
| `internal/entry` | `service`, `config`, `core` |
| `internal/service` | `repo`, `db`, `core` |
| `internal/repo` | `db`, `core` |
| `internal/client` | `core` |
| `internal/db` | the SQLite driver |
| `internal/core` | `core` and the pure standard library |
| `internal/testmodel` | the standard library only |

`cmd/<app>/main.go` is the composition root, like `app.py` in the Python stack. Services use clients through small interfaces the service package declares, so tests can substitute recorded responses. Repositories are never faked: services are tested against real SQLite, as `topics/sqlite.md` requires. Read-only entry points may also import `repo`. Writes always go through a service.

For `internal/core`, depguard runs in strict mode:

```yaml
    depguard:
      rules:
        core:
          list-mode: strict
          files: ["**/internal/core/**"]
          allow: [$gostd, <module>/internal/core]
          deny:
            - { pkg: os, desc: "core does no I/O" }
            - { pkg: io/fs, desc: "core does no I/O" }
            - { pkg: path/filepath, desc: "core does no I/O; use path for pure string work" }
            - { pkg: net, desc: "core does no I/O" }
            - { pkg: os/exec, desc: "core does no I/O" }
            - { pkg: syscall, desc: "core does no I/O" }
            - { pkg: database/sql, desc: "core does no I/O" }
            - { pkg: log, desc: "core does not log" }
            - { pkg: log/slog, desc: "core does not log" }
            - { pkg: crypto/rand, desc: "randomness arrives as an argument" }
            - { pkg: math/rand, desc: "randomness arrives as an argument" }
            - { pkg: unsafe, desc: "not in the core" }
            - { pkg: reflect, desc: "not in the core" }
        no-math-rand-v1:
          files: [$all]
          deny:
            - { pkg: "math/rand$", desc: "use crypto/rand, or math/rand/v2 outside security code" }
```

Imports cannot catch calls to `time.Now` or its relatives, since the core may use the `time` package's types. forbidigo bans them in the core, with type analysis on so a renamed import cannot slip through:

```yaml
    forbidigo:
      analyze-types: true
      forbid:
        - pattern: ^time\.(Now|Since|Until|Sleep|After|AfterFunc|Tick|NewTimer|NewTicker)$
          msg: time arrives as an argument in the core
```

gochecknoglobals keeps package-level variables out of the core, apart from sentinel errors.

When first setting up a project, confirm each depguard rule, the forbidigo rule, and gochecknoglobals fail on a deliberate violation. Glob syntax and option names have changed between golangci-lint versions.

## Core conventions

- **Domain types.** A type with rules has unexported fields and a constructor that checks them, such as `ParseChecksum(s string) (Checksum, error)`. IDs and units are defined types, such as `type DirectoryID string`, never a bare `string` or `int64` in a core signature.
- **Closed sets** are defined string types with constants and a parse function. `exhaustive` keeps every `switch` over them complete.
- **Values in, values out.** A core function never modifies a slice, map, or pointer it received. It copies first (`slices.Clone`, `maps.Clone`) and returns new values. Go passes slices and maps by reference, so this is the rule most easily broken by accident. Properties for T1 code check that inputs are unchanged.
- **Time** arrives as an argument (`now time.Time`), in UTC. Times are compared with `Equal`, never `==`, which also compares the location and the monotonic reading.
- **Money** is an `int64` count of minor units. Never a float.
- **Side effects.** A function that decides on a side effect returns a description of it, such as a plan struct, for the shell to carry out.
- **Errors.** Expected domain failures are errors defined in `core/errors.go`, as sentinel values or one error type, and callers check them with `errors.Is` or `errors.As`. The core never panics on input. A panic means a broken internal invariant.
- **No `context.Context`, logging, or global state** in the core. The shell takes `ctx context.Context` as the first parameter of every function that does I/O.

## Cryptography and randomness

- **Library order.** The standard library's `crypto/*` first, then `golang.org/x/crypto`. Any other cryptography package needs a recorded reason in the project spec. Never implement a primitive. Projects that encrypt data follow toolshed's encryption standard.
- **Randomness.** Anything security-related uses `crypto/rand`. `math/rand` (v1) is banned everywhere. `math/rand/v2` is allowed only for non-security uses, and never in the core, which receives random values as arguments.
- **Deterministic tests.** Since Go 1.26, most `crypto/*` functions ignore the random reader passed to them and always use the system source. Tests that need repeatable output call `testing/cryptotest.SetGlobalRandom(t, seed)`, which covers `crypto/rand` and every implicit source in `crypto/...`. It affects the whole process, so those tests can't use `t.Parallel()`. Production code has no switch, flag, or global that replaces the random source.
- **Fixed vectors.** Every cryptographic format the project defines has test vectors under `testdata/`. When two codebases share a format, each tests that it reads what the other writes.
- **Keys in memory.** Unlocked keys and passwords are never written to disk, logged, or put in an error message.

## Streaming

Files and network bodies are processed through `io.Reader` and `io.Writer`, never read whole into memory. Large-input tests use generated streams instead of fixtures.

## CLI

- The CLI library is open question 3. The candidate is the standard `flag` package, with one `flag.FlagSet` per subcommand.
- **Passwords** are read from the terminal with `golang.org/x/term` without echo. Never from flags, arguments, or environment variables, which leak into shell history, process listings, and logs.
- **Exit codes** are documented, and `0` means everything requested succeeded. A command that partly fails exits non-zero.
- Output meant for scripts goes to stdout. Diagnostics and logs go to stderr.

## SQLite

These implement `topics/sqlite.md` with `database/sql` and `modernc.org/sqlite`.

- **Connections.** `database/sql` keeps a pool, so per-connection settings go in the DSN rather than through `db.Exec`, which only reaches one pooled connection. One helper in `internal/db` opens every database with `_pragma=foreign_keys(1)`, `_pragma=journal_mode(WAL)`, `_pragma=busy_timeout(5000)`, and `_txlock=immediate`, so every `BeginTx` issues `BEGIN IMMEDIATE`. Confirm the parameter names against the pinned driver version.
- **Transactions.** A `db.InTx(ctx, db, func(tx *sql.Tx) error) error` helper commits if the function returns nil and rolls back otherwise. Repository functions take a small interface that both `*sql.DB` and `*sql.Tx` satisfy, and never commit or roll back.
- **SQL** is written in the open as `.sql` text, never built by string concatenation. Whether it lives as `const` blocks in each repository file or is compiled by a generator such as sqlc is open question 2. Either way, generated types never leave `internal/repo`, and if a generator is used, CI fails if regenerating changes any file.
- **Migrations.** Numbered `.sql` files in `internal/db/migrations/`, embedded with `go:embed`. Whether a small project-owned runner (recording the version in `PRAGMA user_version`) or a migration library applies them is open question 2. Either way, the snapshot `topics/sqlite.md` requires is taken before anything is applied.
- **Timestamps** are stored as ISO 8601 UTC text, written and parsed by the repository in one format, never by the driver's default time handling.

## External services

These implement the rules in `core.md`.

- Clients live in `internal/client/`.
- Every `http.Client` has a `Timeout`, and its transport sets dial, TLS handshake, and response header timeouts. `http.DefaultClient` and the package-level `http.Get` family are never used. `noctx` requires every request to carry a context.
- An SDK client, such as a cloud provider's, is wrapped in the project's own client type, which converts its responses and errors into domain types.
- Clients are tested through an injected `http.RoundTripper`, or a fake of the SDK's interface, that serves recorded responses from `testdata/`. No test opens a socket to reach them.

**No network in the test suite.** Go has nothing like pytest-socket that blocks sockets inside the test process. The block is layered instead:

- Code reaches the network only through clients injected from the composition root, so a test that forgets to inject a fake has no real client to fall back on.
- The core cannot import `net`, and `http.DefaultClient` is never used.
- CI downloads modules first, then runs `go test` with networking off, inside a container started with `--network none`. Agents run tests in the same way in the sandbox.

## Configuration and secrets

`internal/config` implements the configuration rules of the project type and returns a settings struct, built once at startup and passed down by value. Nothing else reads the environment.

Secret values are wrapped in a `Secret` type whose `String`, `GoString`, `Format`, `MarshalJSON`, and `LogValue` methods all return `***`. Code calls `Reveal()` only at the point of use. This keeps secrets out of `fmt` output, logs, and error messages.

## Logging

`log/slog`, configured once in `main`. The project type decides where logs go and in what format. Services write JSON lines to stdout as `project-types/service.md` describes. The core does not log. Services and clients receive a `*slog.Logger` from the composition root and never use the package-level default.

## Shutdown

`main` derives its root context from `signal.NotifyContext(ctx, os.Interrupt, syscall.SIGTERM)` and passes it down. A long-running command stops at the next safe point when the context is cancelled, and leaves no partial state behind. A server calls `http.Server.Shutdown` with a timeout shorter than the runner's stop timeout, then closes the database.

## Container image

This implements the container contract in `project-types/service.md`, for services only.

```dockerfile
FROM golang:<exact version>@sha256:<digest> AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY cmd ./cmd
COPY internal ./internal
RUN CGO_ENABLED=0 go build -trimpath -o /out/app ./cmd/<app> \
 && mkdir /out/data

FROM gcr.io/distroless/static:nonroot@sha256:<digest>
COPY --from=build /out/app /app
COPY --from=build --chown=nonroot:nonroot /out/data /data
ENV DATA_DIR=/data
USER nonroot
EXPOSE 8000
HEALTHCHECK CMD ["/app", "healthcheck"]
CMD ["/app", "serve"]
```

- The distroless image has no shell or curl, so the binary has a `healthcheck` subcommand that requests `/health` on `127.0.0.1` and exits 0 or 1.
- `/data` is created in the build stage and copied with the `nonroot` user's ownership, since the final image cannot run `mkdir`.
- `.dockerignore` also excludes `bin`, `tools`, and every `testdata` directory.

## Testing

- **Example tests** are table-driven, with `t.Run` subtests and `t.Helper()` in shared helpers. Comparisons use the standard library (`==`, `slices.Equal`, `maps.Equal`, `bytes.Equal`). No assertion library.
- **Properties.** One test per invariant at minimum, named like `TestINV3_BalanceNeverNegative` in a file named `inv3_balance_test.go`, using `rapid.Check`. Generators in `internal/testgen` build real domain types through their constructors.
- **Stateful tests.** rapid's state machine support (`t.Repeat` with a map of actions) runs the same operations against the implementation and the reference model in `internal/testmodel`, checking they agree after every step.
- **Failures found by rapid.** Fix the code, then add an example test that reproduces the minimized case. Do not narrow the generator to avoid it. rapid's failure files under `testdata/rapid/` are gitignored.
- **Runs.** rapid's default of 100 cases per property locally. CI passes `-rapid.checks=1000`.
- **Fuzzing.** Every parser of untrusted input, such as file headers, key files, and configuration, has a native fuzz target. Its seed corpus in `testdata/fuzz/` runs as part of every `go test`. CI also runs each target for a short fixed time through `make fuzz`. A crash it finds is fixed, and the input is kept in the corpus.
- **Golden files** live in `testdata/` and are rewritten only through an explicit `-update` flag. A changed golden file is listed in the change report, since it can hide a loosened test.
- **Race detector.** `go test -race ./...` everywhere the tests run.
- **SQLite.** Repository and schema tests follow `topics/sqlite.md`, against a database file in `t.TempDir()` built by the real migration runner.
- **Mutation.** Run the mutation tool over `internal/core` whenever the core changes. T1 code needs every survivor killed or justified. T2 code reports the score. The tool is open question 1. Until it is settled, a project without a working tool stops and asks rather than dropping mutation testing.

## Documentation

- **CLI docs.** `docs/cli.md`, generated by `make docs` from each command's `-h` output. A test fails if the committed file differs from freshly generated output.
- **API docs.** For a service, `docs/openapi.yaml`, covering the API routes. A test compares every route registered on the server's `http.ServeMux` with the spec, and fails on anything missing or extra.
- **Package docs.** Every package has a doc comment saying what it is for and which layer it belongs to.

## Pre-commit hooks

These are added to the betterleaks hook from `core.md`. They run the pinned tools that `make tools` installs, so versions match CI exactly.

```yaml
  - repo: local
    hooks:
      - id: golangci-lint
        name: golangci-lint
        entry: bin/golangci-lint run
        language: system
        types: [go]
        pass_filenames: false
      - id: go-mod-tidy
        name: go mod tidy
        entry: go mod tidy -diff
        language: system
        files: (\.go|go\.mod|go\.sum)$
        pass_filenames: false
```

- **Setup.** Project setup runs `make tools` and `pre-commit install`, and `CLAUDE.md` says so.
- **Tests stay out of the hook.** They run in `make check` and in CI.
- **CI.** CI runs `make tools`, then `pre-commit run --all-files`.

## Required checks

A single `make check` target runs the first four. None of them need the network once modules are downloaded. The change report lists the result of each check that ran.

| Check | Command | When |
| --- | --- | --- |
| Lint and format | `bin/golangci-lint run` (includes `go vet`) | Every change |
| Modules | `go mod tidy -diff` and `go mod verify` | Every change |
| Tests | `go test -race ./...` (with `-rapid.checks=1000` in CI) | Every change |
| Build | `CGO_ENABLED=0 go build -trimpath ./...` | Every change |
| Fuzz | `make fuzz` | Every change, in CI |
| Mutation | `make mutate` (on `internal/core`) | Any change under `internal/core/` |
| Vulnerabilities | `go tool -modfile=tools/go.mod govulncheck ./...` | Every change, in CI |
| Secrets | betterleaks hook, then a scan of the PR's commits in CI | Every commit |
| Image | `docker build`, then the smoke tests against the running container | Services, every change, in CI |

## Open questions

These are settled during the first Go project, bt, and recorded here. Python's standard library is small and its ecosystem has settled defaults, while Go's standard library is large and its third-party choices are less settled. So each question asks whether Go's standard library is enough, or whether a small set of libraries should become the standard.

1. **Mutation testing tool.** gremlins is the candidate. It is less mature than mutmut or StrykerJS, so the question is whether it runs on the project's Go version and reports survivors usably. The fallback is a project-owned script that removes one protection at a time, like the sandbox's `tests/mutate`.
2. **SQL and migrations.** Hand-written SQL constants plus a small embedded migration runner, or a standard pair of libraries such as sqlc and golang-migrate.
3. **CLI library.** The standard `flag` package, or a library such as cobra for command trees with subcommands.
