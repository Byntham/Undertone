use repo_lint::{lint, personal_details};

fn rules(path: &str, text: &str) -> Vec<&'static str> {
    lint(path, text)
        .into_iter()
        .map(|found| found.rule)
        .collect()
}

#[test]
fn comments_fail_in_every_language() {
    for (path, text) in [
        ("a.rs", "// note\nfn a() {}\n"),
        ("a.rs", "/// docs\nfn a() {}\n"),
        ("a.rs", "/* note */ fn a() {}\n"),
        ("a.swift", "let a = 1 // note\n"),
        ("a.swift", "/* note */\nlet a = 1\n"),
        ("a.toml", "a = 1 # note\n"),
        ("a.yml", "a: 1 # note\n"),
        ("a.sh", "echo a # note\n"),
        ("check", "#!/usr/bin/env bash\n# note\necho a\n"),
    ] {
        assert_eq!(rules(path, text), ["no-comments"], "{path}: {text}");
    }
}

#[test]
fn linked_and_required_comments_pass() {
    for (path, text) in [
        ("a.rs", "// https://example.com/issues/1\nfn a() {}\n"),
        ("a.rs", "const A: &str = \"// text\";\n"),
        ("a.sh", "#!/usr/bin/env bash\necho \"# text\"\n"),
        ("Package.swift", "// swift-tools-version: 6.2\nlet a = 1\n"),
    ] {
        assert!(rules(path, text).is_empty(), "{path}: {text}");
    }
}

#[test]
fn suppressions_fail_even_with_a_link() {
    assert_eq!(
        rules("a.rs", "#[allow(dead_code)]\nfn a() {}\n"),
        ["no-suppressions"]
    );
    assert_eq!(
        rules("a.rs", "#![expect(unused)]\nfn a() {}\n"),
        ["no-suppressions"]
    );
    assert_eq!(
        rules(
            "a.swift",
            "// swift-format-ignore https://example.com\nlet a = 1\n"
        ),
        ["no-suppressions"]
    );
}

#[test]
fn timers_belong_to_the_clock() {
    let swift = "func a() async throws { try await Task.sleep(for: .seconds(1)) }\n";
    let rust = "fn a() { std::thread::sleep(B); }\n";
    assert_eq!(rules("mac/Sources/Home/A.swift", swift), ["no-timers"]);
    assert_eq!(rules("crates/providers/src/a.rs", rust), ["no-timers"]);
    assert!(rules("mac/Sources/Clock/A.swift", swift).is_empty());
    assert!(rules("crates/providers/src/clock.rs", rust).is_empty());
}

#[test]
fn core_stays_pure() {
    for text in [
        "use std::fs;\n",
        "use std::{fmt, process};\n",
        "fn a() { std::env::args(); }\n",
        "use std::time::Instant;\n",
    ] {
        assert_eq!(rules("crates/core/src/a.rs", text), ["pure-core"], "{text}");
        assert!(rules("crates/storage/src/a.rs", text).is_empty(), "{text}");
    }
}

#[test]
fn dependencies_point_inward() {
    let core = "[package]\nname = \"undertone-core\"\n[dependencies]\nundertone-storage = {}\n";
    let alias = "[package]\nname = \"undertone-core\"\n[dependencies]\nx = { package = \"undertone-storage\" }\n";
    let storage = "[package]\nname = \"undertone-storage\"\n[dependencies]\nundertone-core = {}\n";
    let unknown = "[package]\nname = \"extra\"\n";
    assert_eq!(
        rules("crates/core/Cargo.toml", core),
        ["dependency-direction"]
    );
    assert_eq!(
        rules("crates/core/Cargo.toml", alias),
        ["dependency-direction"]
    );
    assert!(rules("crates/storage/Cargo.toml", storage).is_empty());
    assert_eq!(
        rules("crates/extra/Cargo.toml", unknown),
        ["dependency-direction"]
    );
}

#[test]
fn usernames_stay_out_of_every_file() {
    let count = |text: &str, user: &str| personal_details("NOTES.md", text, user).len();
    assert_eq!(
        count("Ask Jordan first.\nSee /home/jordan/x\n", "jordan"),
        2
    );
    assert_eq!(count("The Jordanian desert\n", "jordan"), 0);
    assert_eq!(count("The runner starts\n", "runner"), 0);
    assert_eq!(count("anything\n", ""), 0);
}
