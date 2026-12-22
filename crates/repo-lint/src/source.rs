use std::path::Path;

use tree_sitter::{Language, Node, Parser, Tree};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Syntax {
    Bash,
    Rust,
    Swift,
    Toml,
    Yaml,
}

impl Syntax {
    fn detect(path: &str, text: &str) -> Option<Self> {
        match Path::new(path).extension().and_then(|ext| ext.to_str()) {
            Some("rs") => Some(Self::Rust),
            Some("swift") => Some(Self::Swift),
            Some("toml") => Some(Self::Toml),
            Some("yml" | "yaml") => Some(Self::Yaml),
            Some("sh") => Some(Self::Bash),
            None if text.starts_with("#!") => Some(Self::Bash),
            _ => None,
        }
    }

    fn grammar(self) -> Language {
        match self {
            Self::Bash => tree_sitter_bash::LANGUAGE.into(),
            Self::Rust => tree_sitter_rust::LANGUAGE.into(),
            Self::Swift => tree_sitter_swift::LANGUAGE.into(),
            Self::Toml => tree_sitter_toml_ng::LANGUAGE.into(),
            Self::Yaml => tree_sitter_yaml::LANGUAGE.into(),
        }
    }
}

pub struct Source {
    pub path: String,
    pub text: String,
    pub syntax: Syntax,
    tree: Tree,
}

impl Source {
    pub fn parse(path: &str, text: String) -> Option<Self> {
        let syntax = Syntax::detect(path, &text)?;
        let mut parser = Parser::new();
        parser.set_language(&syntax.grammar()).ok()?;
        let tree = parser.parse(&text, None)?;
        Some(Self {
            path: path.to_owned(),
            text,
            syntax,
            tree,
        })
    }

    pub fn nodes(&self) -> Vec<Node<'_>> {
        let mut found = Vec::new();
        let mut pending = vec![self.tree.root_node()];
        while let Some(node) = pending.pop() {
            found.push(node);
            pending.extend((0..node.child_count()).filter_map(|index| node.child(index)));
        }
        found.sort_by_key(Node::start_byte);
        found
    }

    pub fn text_of(&self, node: Node<'_>) -> &str {
        self.text.get(node.byte_range()).unwrap_or_default()
    }
}
