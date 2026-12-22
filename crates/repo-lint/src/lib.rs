mod personal;
mod rules;
mod source;
mod violation;

pub use personal::personal_details;
pub use source::Source;
pub use violation::Violation;

pub fn lint(path: &str, text: &str) -> Vec<Violation> {
    let Some(source) = Source::parse(path, text.to_owned()) else {
        return Vec::new();
    };
    rules::ALL.iter().flat_map(|rule| rule(&source)).collect()
}
