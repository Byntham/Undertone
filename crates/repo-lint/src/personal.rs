use crate::Violation;

const SHARED_ACCOUNTS: &[&str] = &["", "admin", "root", "runner", "user"];

pub fn personal_details(path: &str, text: &str, username: &str) -> Vec<Violation> {
    let username = username.to_lowercase();
    if SHARED_ACCOUNTS.contains(&username.as_str()) {
        return Vec::new();
    }
    text.lines()
        .enumerate()
        .filter(|(_, line)| {
            line.to_lowercase()
                .split(|character: char| !character.is_alphanumeric())
                .any(|word| word == username)
        })
        .map(|(index, _)| Violation {
            path: path.to_owned(),
            line: index + 1,
            rule: "no-personal-details",
            fix: "This repo is public. Write \"the user\", or use $HOME in paths.".to_owned(),
        })
        .collect()
}
