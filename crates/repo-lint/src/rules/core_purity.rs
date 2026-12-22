use crate::source::Syntax;
use crate::{Source, Violation};

const FORBIDDEN: &[&str] = &[
    "Instant",
    "SystemTime",
    "env",
    "fs",
    "io",
    "net",
    "process",
    "thread",
];
const PATH_PARENTS: &[&str] = &[
    "scoped_identifier",
    "scoped_type_identifier",
    "scoped_use_list",
    "use_as_clause",
    "use_list",
];

pub(crate) fn check(source: &Source) -> Vec<Violation> {
    if source.syntax != Syntax::Rust || !source.path.starts_with("crates/core/src/") {
        return Vec::new();
    }
    source
        .nodes()
        .into_iter()
        .filter(|node| FORBIDDEN.contains(&source.text_of(*node)))
        .filter(|node| {
            node.child_count() == 0
                && node
                    .parent()
                    .is_some_and(|parent| PATH_PARENTS.contains(&parent.kind()))
        })
        .map(|node| Violation {
            path: source.path.clone(),
            line: node.start_position().row + 1,
            rule: "pure-core",
            fix: format!(
                "crates/core only decides; it never uses `{}`. Return an effect and let \
                 crates/providers, crates/storage or the Mac app carry it out.",
                source.text_of(node)
            ),
        })
        .collect()
}
