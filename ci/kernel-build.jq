# Only match a complete Conventional Commits prefix at the start of a push message.
(.head_commit.message // "")
| test("^[a-z][a-z0-9_-]*[(]no-build[)]!?:"; "i")
| not
