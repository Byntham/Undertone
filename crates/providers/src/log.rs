use std::fmt::Arguments;
use std::io::{Write, stderr};

pub fn note(message: Arguments<'_>) {
    writeln!(stderr(), "{message}").ok();
}
