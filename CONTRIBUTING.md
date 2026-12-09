# Welcome to the Swift Log community

A unified logging API for Swift server and client applications.

We welcome contributors of all backgrounds and experience levels. A community with diverse perspectives builds software with lasting impact.

[🤝 How you can help](#how-you-can-help) · [⚙️ Setting up your environment](#setting-up-your-environment) · [📝 Submitting issues and pull requests](#submitting-issues-and-pull-requests) · [❤️ Code of conduct](#code-of-conduct)

## How you can help

- Report bugs with clear, reproducible steps
- Provide feedback on issues and pull requests based on your unique use case
- Propose and implement enhancements of all sizes, following the [Proposals process](Sources/Logging/Docs.docc/Proposals/Proposals.md)
- Improve documentation and API reference guides
- Add or enhance tests to improve reliability and coverage, including tests that cover edge cases
- Share your experience by speaking about Swift Log at conferences or meetups

Look for issues tagged [good first issue](#good-first-issues) to familiarize yourself with the project.

## Setting up your environment

The package supports the latest patch releases of the [last three](https://github.com/swiftlang/project-operations/blob/main/github-policies.md#principles) minor official Swift releases.

Clone the repository and build:

```sh
git clone https://github.com/apple/swift-log.git
cd swift-log
swift test
```

## Submitting issues and pull requests

We maintain high standards to ensure quality across the project.

Your contributions are evaluated on:

- Technical quality and correctness
- Adherence to existing conventions and architectural patterns
- Demonstrated understanding of the implementation and its implications
- Clarity of communication
- Maintainability

You may use productivity tools, including AI-assisted coding, to help you work more efficiently.
However, you remain fully accountable for all submitted code, issues, pull requests, and comments.
AI-generated content must meet the same standards as human-written contributions. Review, validate, and, as needed,
refine or rearrange AI-assisted work so the final contribution reflects your human creativity, understanding, and
control. Use your voice and expression when producing written materials. Misuse of AI tools in your contributions
and conversations may be considered a violation of our [Code of Conduct](https://github.com/apple/.github/blob/main/CODE_OF_CONDUCT.md).

### Issues

Before submitting an issue:

- Search [existing issues](https://github.com/apple/swift-log/issues) to avoid duplicates.
- Write a clear, concise title and a detailed description. Ensure all information is accurate and fully understood by you.
- Include precise steps to reproduce the issue, expected behavior, and actual behavior. Verify these steps yourself.
- Specify your environment, package version, and any relevant configurations.
- Explain the severity and impact of the problem.
- For security issues, please file a [security advisory](https://github.com/apple/swift-log/security). Do **not** open a public GitHub issue.

Please follow the [issue template](https://github.com/apple/swift-log/issues/new?template=bug_report.md) when describing the issue.

#### Good first issues

[Good first issues](https://github.com/apple/swift-log/contribute) are mentoring opportunities. They help you learn the codebase, build your foundation as a contributor, and grow into an active participant in the community.

These issues are about the journey, not the fastest path to a solution. If you use AI-assisted tools on these issues, use them in a way that supports your learning. Make sure you can explain your approach and that your work meets our standards above.

#### Proposing features

We welcome feature requests. Describe the proposed changes needed and why they matter in an issue. Please do not start with a pull request. When a new feature starts taking shape, follow the [Proposals process](Sources/Logging/Docs.docc/Proposals/Proposals.md) to open a new proposal and have an opportunity to discuss it with a broader community.

### Pull requests

⚠️ **Important:** You should submit an issue and get maintainer acknowledgment before doing complex work, such as any API or behavior change.

Pull requests represent proposed solutions or enhancements. They should match an open issue but may not always.
When submitting a pull request, verify it meets these expectations:

- Address the stated problem or feature request completely and effectively. You must fully understand and validate your proposed solution.
- Ensure the solution is thorough, handles edge cases, and integrates cleanly.
- Include comprehensive tests that validate your changes and prevent regressions.
- Follow the [pull request template](.github/PULL_REQUEST_TEMPLATE.md) when describing your PR.
- Make sure [automated CI checks](#running-ci) pass for your PR. Ask for guidance when unsure how to interpret CI results.

Not yet ready for a review, but want to share code changes in a discussion? Open a draft pull request. You can mark it Ready for review later.

#### Pull request style guide and format

Follow our coding style and formatting to maintain a consistent, readable codebase.

- Conform to the established protocols and design patterns.
- Do not add dependencies. The `Logging` module has zero dependencies, and we do not accept a pull request that adds one.
- Format code using `swift-format -r -i -p .` in the repository root before you push.
- Add every new source file of the `Logging` and `InMemoryLogging` targets to the `CMakeLists.txt` of that target.
- Write comprehensive and clear documentation. Concisely explain the _why_ behind non-obvious decisions. Avoid repeated explanations and restating the implementation in prose.
- Write clear, concise, and descriptive commit messages.
- Write a clear and concise pull request description following the template and the [Code of Conduct](https://github.com/apple/.github/blob/main/CODE_OF_CONDUCT.md).

#### Testing

All contributions require thorough testing across all the platforms and Swift versions the package supports.

**Local testing:** Ensure all existing tests pass on your host platform before submitting:

```sh
swift test
```

**Automated tests:** New features and bug fixes require corresponding automated tests that validate the intended behavior and prevent regressions.

**Benchmarks:** Changes that can affect performance require benchmark verification. The benchmark packages are in the `Benchmarks` directory. Run one with the `--package-path` option:

```sh
swift package --package-path Benchmarks/NoTraits benchmark
```

#### Running CI

CI runs on every pull request. For a pull request from an external contributor, a maintainer must approve the
workflows before they run.

You can run the GitHub Actions workflows locally using [act](https://github.com/nektos/act). To run all the jobs that run on a pull
request, use the following command:

```sh
act pull_request
```

To run just a single job, use `workflow_call -j <job>`, and specify the inputs the job expects. For example, to run just format check:

```sh
act workflow_call -j soundness --input format_check_enabled=true
```

## Code of conduct

We are committed to fostering a community where different experiences and perspectives come together to create and collaborate. Good collaboration depends on honest feedback and respect for the time and effort every contributor brings to this project. [Please review our Code of Conduct](https://github.com/apple/.github/blob/main/CODE_OF_CONDUCT.md); all community members are expected to adhere to it.
