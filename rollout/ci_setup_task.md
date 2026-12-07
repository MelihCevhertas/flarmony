# Task <ID> — CI setup: GitHub Actions on push to main
Brief: {{tr:Projeye GitHub Actions CI'ı kurar: main'e her push'ta testler GitHub'da koşar (<owner>, 2 Aralık).|en:Sets up GitHub Actions CI: the tests run on GitHub on every push to main (<owner>, 2 Dec).}}
Written by: <run_id>
Protected: .github/workflows/ci.yml

<owner>, 2 Dec 2026: every project gets CI first. Flarmony pushes this project's main branch once a night (only the last
commit that passed its test gate) and reads the run of `.github/workflows/ci.yml` for that commit with `gh`. A failed
run becomes a P1 fix for the reviewer. Deploys are separate and run only from <owner>'s own `v*` tags: this task adds no
deploy, no tag, no release and no secret, and it pushes nothing.

Runners: GitHub-hosted `ubuntu-latest` (private repositories spend the account's monthly minutes; a macOS minute costs
about ten Linux minutes, so macOS only for a step that cannot run anywhere else, and say why in the report).

## Steps
1. Read `<reports>/CI_DISCOVERY.md` if it exists. Otherwise find the same facts first: the git remote, the toolchain
   versions the project pins (pubspec.yaml environment, .fvmrc, .tool-versions, others), every test suite with its
   command and what it needs (Docker, a local Supabase stack, an emulator, a simulator, macOS, a secret), and the files
   the tests need that are not committed.
2. Write `.github/workflows/ci.yml`:
   - `name: ci`; `on:` push to the project's main branch and `workflow_dispatch`; never on tags, never
     `pull_request_target`. `permissions: contents: read`. `concurrency:` group `ci-${{ github.ref }}`,
     `cancel-in-progress: true`. Each job `timeout-minutes: 25`.
   - The toolchain at the versions the project pins (Flutter: `subosito/flutter-action@v2` with that exact version and
     `cache: true`; Dart, Python/uv, Node, Godot the same way). Actions pinned to at least a major version.
   - The steps the project has, in this order: dependencies (`flutter pub get`, `uv sync`, `npm ci`, …), format check,
     analyze (warnings fatal unless <decfile> says otherwise), every unit and widget test suite, the project's own
     test scripts. With a `supabase/` folder: `supabase/setup-cli@v1`, `supabase start` (only the services the tests
     need), `supabase db reset`, `supabase test db`: the local stack only, never `--linked` or a project ref. A build
     check where it is cheap on Linux (`flutter build web`; `flutter build apk --debug` only if the project ships
     Android and the job stays in its time). No test that needs an emulator or a simulator.
   - No secret. A test that needs one is skipped in CI with a clear reason and listed in the report. A file the tests
     need that is not committed (`.env`, generated code) is made in the job from a committed template or generator;
     never commit a secret.
3. Check locally what runs without the heavy lock: the same format, analyze and unit test commands. Run `actionlint`
   on the file if it is installed (install nothing globally).
4. Commit `.github/workflows/ci.yml` (and only a committed template or a test fix that step 2 needed) with the message
   "ci: GitHub Actions on push to main". Do not push: Flarmony pushes at night.

## Done when
- `.github/workflows/ci.yml` runs on push to main and on workflow_dispatch, uses no secret and deploys nothing.
- Every test suite the project has runs in it, or the report says why not.
- The local format, analyze and unit tests pass.

## Report
`<reports>/task_<ID>.md`: Status line; append-only Progress with times (date -u); the workflow's jobs and steps in one
list; the minutes one run should take (from the local timings) and the minutes a month at one run a night; what CI
cannot run and why; the GitHub repository this project's origin points to (or "no GitHub remote"); whether a push to
main deploys anything today (yes, no or unknown, with the evidence from CI_DISCOVERY.md or the project's files). Ask
<owner> for nothing here: the reviewer asks <owner> whether Flarmony may start pushing.
# end of prompt
