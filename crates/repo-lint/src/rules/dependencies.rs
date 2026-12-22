use crate::{Source, Violation};

const INTERNAL: &[(&str, &[&str])] = &[
    ("repo-lint", &[]),
    ("undertone-bindgen", &[]),
    ("undertone-core", &[]),
    ("undertone-stand-in", &[]),
    ("undertone-providers", &["undertone-core"]),
    ("undertone-storage", &["undertone-core"]),
    (
        "undertone-bridge",
        &["undertone-core", "undertone-providers", "undertone-storage"],
    ),
    (
        "undertone-cli",
        &["undertone-core", "undertone-providers", "undertone-storage"],
    ),
];

pub(crate) fn check(source: &Source) -> Vec<Violation> {
    if !source.path.starts_with("crates/") || !source.path.ends_with("/Cargo.toml") {
        return Vec::new();
    }
    let Ok(manifest) = source.text.parse::<toml::Table>() else {
        return vec![violation(source, "Cargo.toml does not parse.".to_owned())];
    };
    let name = manifest
        .get("package")
        .and_then(|package| package.get("name"))
        .and_then(toml::Value::as_str)
        .unwrap_or_default();
    let Some((_, allowed)) = INTERNAL.iter().find(|(known, _)| *known == name) else {
        return vec![violation(
            source,
            format!("Add `{name}` to INTERNAL in crates/repo-lint/src/rules/dependencies.rs."),
        )];
    };
    manifest
        .get("dependencies")
        .and_then(toml::Value::as_table)
        .into_iter()
        .flatten()
        .map(|(key, details)| {
            let renamed = details.get("package").and_then(toml::Value::as_str);
            renamed.unwrap_or(key)
        })
        .filter(|key| key.starts_with("undertone-") && !allowed.contains(key))
        .map(|key| {
            violation(
                source,
                format!(
                    "`{name}` may not depend on `{key}`. Move the shared type into undertone-core."
                ),
            )
        })
        .collect()
}

fn violation(source: &Source, fix: String) -> Violation {
    Violation {
        path: source.path.clone(),
        line: 1,
        rule: "dependency-direction",
        fix,
    }
}
