use crate::source::Syntax;
use crate::{Source, Violation};

const RUST_NAMES: &[&str] = &["sleep", "sleep_until", "park_timeout"];
const SWIFT_NAMES: &[&str] = &[
    "Timer",
    "asyncAfter",
    "makeTimerSource",
    "nanosleep",
    "scheduledTimer",
    "sleep",
    "usleep",
];

pub(crate) fn check(source: &Source) -> Vec<Violation> {
    let (names, owner, owned) = match source.syntax {
        Syntax::Rust => (
            RUST_NAMES,
            "a clock.rs module",
            source.path.ends_with("/clock.rs"),
        ),
        Syntax::Swift => (
            SWIFT_NAMES,
            "mac/Sources/Clock",
            source.path.starts_with("mac/Sources/Clock/"),
        ),
        Syntax::Bash | Syntax::Toml | Syntax::Yaml => return Vec::new(),
    };
    if owned {
        return Vec::new();
    }
    source
        .nodes()
        .into_iter()
        .filter(|node| node.kind().ends_with("identifier") && node.child_count() == 0)
        .filter(|node| names.contains(&source.text_of(*node)))
        .map(|node| Violation {
            path: source.path.clone(),
            line: node.start_position().row + 1,
            rule: "no-timers",
            fix: format!(
                "`{}` hides an ordering problem. Wait for the event itself, or if elapsed time \
                 is the feature, use {owner}.",
                source.text_of(node)
            ),
        })
        .collect()
}
