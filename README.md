# codeql-custom-packs

Example repository for authoring, testing, and publishing custom [CodeQL](https://codeql.github.com/) query packs for the `oodles-noodles` organization, and for consuming them in code scanning.

## Repository layout

```
.
├── codeql-workspace.yml                 # Lets packs in this repo reference each other via ${workspace}
├── javascript/
│   ├── src/                             # The query pack that gets published
│   │   ├── qlpack.yml                   # name: oodles-noodles/javascript-custom-queries
│   │   ├── security/EvalCall.ql         # Example query
│   │   └── suites/default.qls           # Default query suite for the pack
│   └── test/                            # Test pack (not published)
│       ├── qlpack.yml
│       └── security/EvalCall/
│           ├── EvalCall.qlref           # Points at the query under test
│           ├── test.js                  # Test source code
│           └── EvalCall.expected        # Expected query results
└── .github/
    ├── codeql/codeql-config.example.yml # Example config for consuming repos
    └── workflows/
        ├── test.yml                     # Compiles and tests packs on every push / PR
        └── publish.yml                  # Publishes packs to GHCR on tag push
```

## Prerequisites

Install the CodeQL CLI. The easiest way is the GitHub CLI extension:

```bash
gh extension install github/gh-codeql
gh codeql set-version latest
alias codeql="gh codeql"   # optional, so the commands below work as written
```

Alternatively, download a [CodeQL bundle](https://github.com/github/codeql-action/releases) and put `codeql` on your `PATH`.

## Generating a new pack

The steps below create a new pack for a language. They use Python as an example; swap in `java`, `csharp`, `go`, `ruby`, `cpp`, `swift`, etc.

### 1. Initialize the pack

```bash
mkdir -p python
codeql pack init oodles-noodles/python-custom-queries --dir python
mv python/python-custom-queries python/src
```

The pack name must be `<scope>/<name>`. The scope (`oodles-noodles`) is the GitHub org that will own the published package.

### 2. Edit `qlpack.yml`

```yaml
name: oodles-noodles/python-custom-queries
version: 0.0.1
library: false
defaultSuiteFile: suites/default.qls
dependencies:
  codeql/python-all: "*"     # standard library for the language
```

| Field | Purpose |
|---|---|
| `name` | `<scope>/<pack-name>`; the scope is the org or user the package is published under. |
| `version` | Semantic version. It must be bumped before every publish because published versions are immutable. |
| `library` | `false` for query packs and `true` for library-only packs. |
| `defaultSuiteFile` | Which queries run when someone references the pack without a path. |
| `dependencies` | Other packs this pack needs, usually `codeql/<lang>-all`. |

Create `suites/default.qls`:

```yaml
- description: Default queries for oodles-noodles/python-custom-queries
- queries: .
- include:
    kind:
      - problem
      - path-problem
```

### 3. Install dependencies

```bash
codeql pack install python/src
```

This downloads `codeql/python-all` and writes `codeql-pack.lock.yml`. Commit the lock file so builds are reproducible.

### 4. Write a query

Create `python/src/security/MyQuery.ql`. Code scanning needs the metadata block to display alerts correctly:

```ql
/**
 * @name Short human-readable name
 * @description What the query finds and why it matters.
 * @kind problem
 * @problem.severity warning
 * @security-severity 6.1
 * @precision medium
 * @id py/oodles-noodles/my-query
 * @tags security
 *       external/cwe/cwe-095
 */

import python

from Call call
where call.getFunc().(Name).getId() = "eval"
select call, "Call to eval."
```

- `@id` must be unique. Prefix it with the org so it never collides with the standard queries.
- `@security-severity` (0.0 to 10.0) together with the `security` tag makes the alert show as a *security* alert with Critical/High/Medium/Low severity.

### 5. Add a test

Create a test pack in `python/test/qlpack.yml`:

```yaml
name: oodles-noodles/python-custom-queries-tests
version: 0.0.0
extractor: python
dependencies:
  oodles-noodles/python-custom-queries: ${workspace}
```

`${workspace}` resolves to the local pack through `codeql-workspace.yml`. Add a glob for the new language there if it isn't already covered.

For each query, add a directory containing:

- `MyQuery.qlref`, which holds the path of the query relative to the query pack root (for example `security/MyQuery.ql`)
- one or more source files that the query should and should not flag
- `MyQuery.expected`, which holds the expected results

Then run the tests:

```bash
codeql pack install python/test
codeql test run python/test
```

If the actual results are what you want, accept them as the new expected output:

```bash
codeql test accept python/test/security/MyQuery
```

### 6. Compile-check the pack

```bash
codeql query compile --check-only python/src
```

### 7. Try it against a real database (optional)

```bash
codeql database create /tmp/db --language=python --source-root=/path/to/some/project
codeql database analyze /tmp/db python/src --format=sarif-latest --output=/tmp/results.sarif
```

## Publishing

### Automatically (recommended)

1. Bump `version` in the pack's `qlpack.yml`.
2. Merge to `main`.
3. Push a tag:

   ```bash
   git tag v0.0.2
   git push origin v0.0.2
   ```

`.github/workflows/publish.yml` publishes the pack to the GitHub Container Registry as `ghcr.io/oodles-noodles/javascript-custom-queries`. Add a `gh codeql pack publish <dir>` step for each new pack you create. The workflow can also be run manually from the Actions tab.

### Manually

```bash
export GITHUB_TOKEN=<token with write:packages>
codeql pack publish javascript/src
```

### Package visibility

New packages are **private** by default. After the first publish, go to **oodles-noodles → Packages → javascript-custom-queries → Package settings** and either:

- change the visibility to **Public**, or
- under **Manage Actions access**, add every repository that will run the queries, with the **Read** role.

## Consuming the packs

Code scanning **advanced setup** (a CodeQL workflow) is required. Default setup does not run custom query packs.

See [`.github/codeql/codeql-config.example.yml`](.github/codeql/codeql-config.example.yml). Copy it to `.github/codeql/codeql-config.yml` in the consuming repository.

### Option A: from GHCR (published pack)

```yaml
packs:
  javascript:
    - oodles-noodles/javascript-custom-queries@~0.0.1                       # default suite
    # - oodles-noodles/javascript-custom-queries:security/EvalCall.ql       # single query
    # - oodles-noodles/javascript-custom-queries:suites/default.qls         # specific suite
```

### Option B: straight from this git repository (no publishing)

```yaml
queries:
  - uses: oodles-noodles/codeql-custom-packs/javascript/src@v0.0.1        # tag, branch, or SHA
```

### Workflow

```yaml
permissions:
  contents: read
  packages: read          # needed to download private packs from GHCR
  security-events: write

steps:
  - uses: actions/checkout@v4
  - uses: github/codeql-action/init@v3
    with:
      languages: javascript-typescript
      config-file: ./.github/codeql/codeql-config.yml
  - uses: github/codeql-action/analyze@v3
```

You can also skip the config file and pass the packs directly: `packs: oodles-noodles/javascript-custom-queries@~0.0.1` on the `init` step.

## References

- [Creating and working with CodeQL packs](https://docs.github.com/en/code-security/codeql-cli/using-the-advanced-functionality-of-the-codeql-cli/creating-and-working-with-codeql-packs)
- [Publishing and using CodeQL packs](https://docs.github.com/en/code-security/codeql-cli/using-the-advanced-functionality-of-the-codeql-cli/publishing-and-using-codeql-packs)
- [Testing custom queries](https://docs.github.com/en/code-security/codeql-cli/using-the-advanced-functionality-of-the-codeql-cli/testing-custom-queries)
- [Customizing your advanced setup for code scanning](https://docs.github.com/en/code-security/code-scanning/creating-an-advanced-setup-for-code-scanning/customizing-your-advanced-setup-for-code-scanning)
