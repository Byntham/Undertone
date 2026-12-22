use std::process::{Command, ExitCode};
use std::{env, fs, io};

fn main() -> io::Result<ExitCode> {
    let listing = Command::new("git")
        .args(["ls-files", "-co", "--exclude-standard"])
        .output()?;
    if !listing.status.success() {
        return Err(io::Error::other("git ls-files failed"));
    }
    let username = env::var("USER").unwrap_or_default();
    let mut violations = Vec::new();
    for path in String::from_utf8_lossy(&listing.stdout).lines() {
        match fs::read(path) {
            Ok(bytes) => {
                let text = String::from_utf8_lossy(&bytes);
                violations.extend(repo_lint::lint(path, &text));
                violations.extend(repo_lint::personal_details(path, &text, &username));
            }
            Err(error) if error.kind() == io::ErrorKind::NotFound => {}
            Err(error) => return Err(error),
        }
    }
    for violation in &violations {
        println!("{violation}");
    }
    Ok(if violations.is_empty() {
        ExitCode::SUCCESS
    } else {
        ExitCode::FAILURE
    })
}
