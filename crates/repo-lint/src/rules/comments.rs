use crate::{Source, Violation};

const KINDS: &[&str] = &[
    "comment",
    "line_comment",
    "block_comment",
    "multiline_comment",
];
const REQUIRED_FIRST_LINES: &[&str] = &["#!", "// swift-tools-version:"];

pub(crate) fn check(source: &Source) -> Vec<Violation> {
    source
        .nodes()
        .into_iter()
        .filter(|node| KINDS.contains(&node.kind()))
        .filter(|node| {
            let text = source.text_of(*node);
            let required = node.start_byte() == 0
                && REQUIRED_FIRST_LINES
                    .iter()
                    .any(|prefix| text.starts_with(prefix));
            !required && !text.contains("https://")
        })
        .map(|node| Violation {
            path: source.path.clone(),
            line: node.start_position().row + 1,
            rule: "no-comments",
            fix: "Delete the comment, then rename or reshape the code until it needs none. \
                  Only a comment linking the https:// issue for someone else's bug may stay."
                .to_owned(),
        })
        .collect()
}
