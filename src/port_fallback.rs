//! Reaches the built-in server through WebSocket on an HTTPS port when the network blocks its
//! regular ports. The choice lives in this process only and is never saved.
use crate::rendezvous_mediator::RendezvousMediator;
use hbb_common::{
    config::{
        get_online_state, keys::OPTION_ALLOW_WEBSOCKET, option2bool, Config, RELAY_PORT,
        RENDEZVOUS_PORT, RENDEZVOUS_SERVERS,
    },
    log,
    rendezvous_proto::{RendezvousMessage, TestNatRequest},
    sleep,
    tcp::FramedStream,
    tokio,
    websocket::{find_fallback_port, get_fallback_port, is_fallback_port_open, set_fallback_port},
    ResultType,
};
use std::sync::{
    atomic::{AtomicBool, Ordering},
    Once,
};

const PROBE_TIMEOUT: u64 = 5_000;
/// Between two checks while a way through is known, and while there is none.
const CHECK_INTERVAL: f32 = 60.;
const RETRY_INTERVAL: f32 = 10.;
/// How long registration may take over UDP before UDP counts as blocked.
const REGISTER_TIMEOUT: f32 = 15.;

/// Whether this process registers the device, and so has an online state to go by.
static REGISTERS: AtomicBool = AtomicBool::new(false);

pub fn start(registers: bool) {
    static ONCE: Once = Once::new();
    if registers {
        REGISTERS.store(true, Ordering::SeqCst);
    }
    ONCE.call_once(|| {
        std::thread::spawn(monitor);
    });
}

fn applies() -> bool {
    let is_builtin = Config::get_rendezvous_servers()
        .iter()
        .all(|x| x.split(':').next() == Some(RENDEZVOUS_SERVERS[0]));
    is_builtin
        && !option2bool(
            OPTION_ALLOW_WEBSOCKET,
            &Config::get_option(OPTION_ALLOW_WEBSOCKET),
        )
}

fn is_offline() -> bool {
    REGISTERS.load(Ordering::SeqCst)
        && !option2bool("stop-service", &Config::get_option("stop-service"))
        && get_online_state() <= 0
}

async fn connect(port: i32) -> ResultType<FramedStream> {
    let target = format!("{}:{}", RENDEZVOUS_SERVERS[0], port);
    match Config::get_socks() {
        Some(proxy) => FramedStream::connect(target.as_str(), None, &proxy, PROBE_TIMEOUT).await,
        None => FramedStream::new(target.as_str(), None, PROBE_TIMEOUT).await,
    }
}

/// Asks for an answer rather than just a connection, which some filters accept themselves.
async fn is_rendezvous_reachable() -> ResultType<bool> {
    let mut stream = connect(RENDEZVOUS_PORT).await?;
    let mut msg = RendezvousMessage::new();
    msg.set_test_nat_request(TestNatRequest::default());
    stream.send(&msg).await?;
    Ok(matches!(
        stream.next_timeout(PROBE_TIMEOUT).await,
        Some(Ok(_))
    ))
}

async fn are_regular_ports_open() -> bool {
    let (rendezvous, relay) = tokio::join!(is_rendezvous_reachable(), connect(RELAY_PORT));
    rendezvous.unwrap_or(false) && relay.is_ok()
}

fn switch_to(port: Option<u16>) {
    if port == get_fallback_port() {
        return;
    }
    match port {
        Some(port) => log::info!("Regular ports are blocked, using port {port}"),
        None => log::info!("Back to the regular ports"),
    }
    set_fallback_port(port);
    if REGISTERS.load(Ordering::SeqCst) {
        RendezvousMediator::restart();
    }
}

#[tokio::main(flavor = "current_thread")]
async fn monitor() {
    loop {
        if !applies() {
            switch_to(None);
            sleep(CHECK_INTERVAL).await;
            continue;
        }
        if let Some(port) = get_fallback_port() {
            if !is_fallback_port_open(port, PROBE_TIMEOUT).await {
                // Another network, or none at all.
                if are_regular_ports_open().await {
                    switch_to(None);
                } else if let Some(port) = find_fallback_port(PROBE_TIMEOUT).await {
                    switch_to(Some(port));
                }
            }
            sleep(CHECK_INTERVAL).await;
            continue;
        }
        let mut blocked = !are_regular_ports_open().await;
        if !blocked && is_offline() {
            // TCP works, but the device registers over UDP.
            sleep(REGISTER_TIMEOUT).await;
            blocked = is_offline();
        }
        if !blocked {
            sleep(CHECK_INTERVAL).await;
            continue;
        }
        match find_fallback_port(PROBE_TIMEOUT).await {
            Some(port) => switch_to(Some(port)),
            None => sleep(RETRY_INTERVAL).await,
        }
    }
}
