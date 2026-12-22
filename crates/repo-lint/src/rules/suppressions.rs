use crate::source::Syntax;
use crate::{Source, Violation};

const SWIFT_MARKERS: &[&str] = &["swift-format-ignore", "swiftlint:"];

pub(crate) fn check(source: &Source) -> Vec<Violation> {
    source
        .nodes()
        .into_iter()
        .filter(|node| {
            let text = source.text_of(*node);
            match source.syntax {
                Syntax::Rust => {
                    node.kind() == "attribute"
                        && (text.starts_with("allow(") || text.starts_with("expect("))
                }
                Syntax::Swift => {
                    node.kind().ends_with("comment")
                        && SWIFT_MARKERS.iter().any(|marker| text.contains(marker))
                }
                Syntax::Bash | Syntax::Toml | Syntax::Yaml => false,
            }
        })
        .map(|node| Violation {
            path: source.path.clone(),
            line: node.start_position().row + 1,
            rule: "no-suppressions",
            fix: "Fix what the lint reports instead of silencing it. If the lint itself is wrong \
                  for this repo, change it in Cargo.toml or mac/.swift-format."
                .to_owned(),
        })
        .collect()
}
