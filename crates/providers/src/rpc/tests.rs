use std::process::Command;
use std::time::Duration;

use serde_json::{Value, json};
use undertone_core::dictation::Failure;

use super::{Connection, Dialect, Exchange, Signal};
use crate::Cancel;

fn agent(script: &str) -> Connection {
    Connection::open(
        Dialect::AgentClient,
        Command::new("bash").args(["-c", script]),
    )
    .unwrap()
}

fn exchange() -> Exchange {
    Exchange::lasting(Duration::from_secs(5))
}

#[test]
fn a_reply_reaches_its_caller() {
    let agent = agent(r#"read -r _; echo '{"id":1,"result":{"ok":true}}'; read -r _"#);
    let reply: Value = exchange().call(&agent, "ask", &json!({})).unwrap();
    assert_eq!(reply, json!({ "ok": true }));
}

#[test]
fn text_arrives_before_the_reply_that_ends_it() {
    let agent = agent(
        r#"read -r _
        echo 'not json'
        echo '{"method":"session/update","params":{"sessionId":"other","n":0}}'
        echo '{"method":"session/update","params":{"sessionId":"mine","n":1}}'
        echo '{"id":1,"result":null}'
        read -r _"#,
    );
    let exchange = exchange();
    agent.subscribe("mine", exchange.listener());
    agent.request("ask", &json!({}), exchange.listener());
    let Signal::Notification { params, .. } = exchange.next().unwrap() else {
        panic!("expected the update first");
    };
    assert_eq!(params["n"], 1);
    assert!(matches!(exchange.next().unwrap(), Signal::Reply(Ok(_))));
}

#[test]
fn an_agent_asking_for_anything_is_refused() {
    let agent = agent(
        r#"echo '{"id":7,"method":"fs/write","params":{"sessionId":"mine"}}'
        read -r answer
        case "$answer" in *'"error"'*'"id":7'*) echo '{"method":"told","params":{"sessionId":"mine"}}';; esac
        read -r _"#,
    );
    let exchange = exchange();
    agent.subscribe("mine", exchange.listener());
    let mut signals = vec![exchange.next().unwrap()];
    signals.extend(exchange.next());
    assert!(
        signals
            .iter()
            .all(|signal| matches!(signal, Signal::Refused | Signal::Notification { .. }))
    );
}

#[test]
fn an_agent_that_dies_is_unreachable_not_slow() {
    let agent = agent("read -r _; exit 1");
    let result = exchange().call::<Value>(&agent, "ask", &json!({}));
    assert_eq!(result.unwrap_err(), Failure::Unreachable);
    assert!(!agent.is_open());
    let again = exchange().call::<Value>(&agent, "ask", &json!({}));
    assert_eq!(again.unwrap_err(), Failure::Unreachable);
}

#[test]
fn a_silent_agent_times_out() {
    let agent = agent("read -r _; read -r _");
    let exchange = Exchange::lasting(Duration::from_millis(50));
    let result = exchange.call::<Value>(&agent, "ask", &json!({}));
    assert_eq!(result.unwrap_err(), Failure::TimedOut);
}

#[test]
fn cancelling_ends_the_wait_even_if_it_came_first() {
    let agent = agent("read -r _; read -r _");
    let cancel = Cancel::default();
    cancel.cancel();
    let exchange = exchange();
    cancel.notify(exchange.listener());
    let result = exchange.call::<Value>(&agent, "ask", &json!({}));
    assert_eq!(result.unwrap_err(), Failure::Cancelled);
}

#[test]
fn sign_in_errors_are_recognised() {
    let agent = agent(
        r#"read -r _; echo '{"id":1,"error":{"code":-32000,"message":"Authentication required"}}'; read -r _"#,
    );
    let result = exchange().call::<Value>(&agent, "ask", &json!({}));
    assert_eq!(result.unwrap_err(), Failure::SignedOut);
}

#[test]
fn an_agent_that_stops_reading_cannot_block_the_caller() {
    let agent = agent("exec sleep 5");
    let exchange = Exchange::lasting(Duration::from_millis(200));
    let recording = "x".repeat(4_000_000);
    let result = exchange.call::<Value>(&agent, "ask", &json!({ "audio": recording }));
    assert_eq!(result.unwrap_err(), Failure::TimedOut);
}

#[test]
fn closing_a_wrapper_script_also_ends_what_it_started() {
    let folder = tempfile::tempdir().unwrap();
    let marker = folder.path().join("pid");
    let script = format!(
        "(echo $BASHPID > {0}.new; mv {0}.new {0}; exec sleep 30) & wait",
        marker.display()
    );
    let wrapper = agent(&script);
    let pid = (0..500)
        .find_map(|_| {
            exchange_for_ten_milliseconds();
            std::fs::read_to_string(&marker).ok()
        })
        .unwrap();
    drop(wrapper);
    let ended = (0..200).any(|_| {
        exchange_for_ten_milliseconds();
        let state = Command::new("ps")
            .args(["-o", "stat=", "-p", pid.trim()])
            .output()
            .unwrap();
        let state = String::from_utf8_lossy(&state.stdout).trim().to_owned();
        state.is_empty() || state.starts_with('Z')
    });
    assert!(ended, "the wrapped process is still running");
}

fn exchange_for_ten_milliseconds() {
    Exchange::lasting(Duration::from_millis(10))
        .next()
        .unwrap_err();
}
