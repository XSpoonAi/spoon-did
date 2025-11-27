"""
Local E2E demo combining spoon-core data models with on-chain calls.

What this does:
1) Starts from running anvil on 8545 (same as local_python_demo).
2) Deploys SpoonIdentityRegistry / SpoonReputationRegistry / SpoonValidationRegistry.
3) Builds AgentCard & AgentDID via spoon-core models (in repo).
4) Registers agent, submits feedback, submits validation, prints results.

Run:
    PATH=$HOME/.foundry/bin:/usr/bin:/bin
    source /tmp/pyweb3/bin/activate  # created earlier by pip venv
    cd spoon-did/contracts
    python scripts/local_sdk_demo.py
"""

import json
import sys
from pathlib import Path
from web3 import Web3

# add spoon-core to path
ROOT = Path(__file__).resolve().parents[3]  # repo root
sys.path.append(str(ROOT / "core" / "spoon_ai" / "identity"))

from did_models import AgentCard, AgentDID  # noqa: E402

RPC = "http://127.0.0.1:8545"
PRIVATE_KEY = "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"
CHAIN_ID = 31337
OUT = Path(__file__).resolve().parents[1] / "out"


def load_artifact(name: str):
    path = OUT / f"{name}.sol" / f"{name}.json"
    with path.open() as f:
        data = json.load(f)
    return data["abi"], data["bytecode"]["object"]


def deploy(w3, abi, bytecode, *ctor_args):
    acct = w3.eth.account.from_key(PRIVATE_KEY)
    contract = w3.eth.contract(abi=abi, bytecode=bytecode)
    tx = contract.constructor(*ctor_args).build_transaction(
        {"from": acct.address, "nonce": w3.eth.get_transaction_count(acct.address), "gas": 6_000_000}
    )
    signed = acct.sign_transaction(tx)
    tx_hash = w3.eth.send_raw_transaction(signed.raw_transaction)
    receipt = w3.eth.wait_for_transaction_receipt(tx_hash)
    return w3.eth.contract(address=receipt.contractAddress, abi=abi), acct


def main():
    w3 = Web3(Web3.HTTPProvider(RPC))

    id_abi, id_bytecode = load_artifact("SpoonIdentityRegistry")
    rep_abi, rep_bytecode = load_artifact("SpoonReputationRegistry")
    val_abi, val_bytecode = load_artifact("SpoonValidationRegistry")

    identity, acct = deploy(w3, id_abi, id_bytecode, w3.eth.account.from_key(PRIVATE_KEY).address)
    reputation, _ = deploy(w3, rep_abi, rep_bytecode, identity.address, acct.address)
    validation, _ = deploy(w3, val_abi, val_bytecode, identity.address, acct.address)

    # Build AgentCard/AgentDID using spoon-core models
    card = AgentCard(
        name="Local Demo Agent",
        description="ERC8004 local test agent",
        capabilities=["trade", "analyze"],
        trust_model="reputation+validation",
        payment_layer="x402",
        memory_primary="ipfs://mem",
    )
    did = AgentDID(
        id="did:spoon:agent:local1",
        controller=[acct.address],
        verification_method=[],
        authentication=[],
        service=[],
        agent_card=card,
    )
    print("Agent Card JSON:", card.model_dump())
    print("DID JSON:", did.to_did_document())

    # grant registrar
    reg_role = identity.functions.REGISTRAR_ROLE().call()
    tx = identity.functions.grantRole(reg_role, acct.address).build_transaction(
        {"from": acct.address, "nonce": w3.eth.get_transaction_count(acct.address), "gas": 300_000}
    )
    signed = acct.sign_transaction(tx)
    w3.eth.wait_for_transaction_receipt(w3.eth.send_raw_transaction(signed.raw_transaction))

    # register
    tx = identity.functions.register("ipfs://agentCard.json").build_transaction(
        {"from": acct.address, "nonce": w3.eth.get_transaction_count(acct.address), "gas": 800_000}
    )
    signed = acct.sign_transaction(tx)
    reg_receipt = w3.eth.wait_for_transaction_receipt(w3.eth.send_raw_transaction(signed.raw_transaction))
    agent_id = identity.events.Registered().process_receipt(reg_receipt)[0]["args"]["agentId"]
    print("Registered agentId:", agent_id)

    # feedback via contract
    fb = (
        88,  # score
        88,  # normalized
        Web3.to_bytes(text="defi").ljust(32, b"\x00"),
        Web3.to_bytes(text="trade").ljust(32, b"\x00"),
        Web3.to_bytes(text="ai").ljust(32, b"\x00"),
        Web3.to_bytes(text="demo").ljust(32, b"\x00"),
        "ipfs://evidence",
        Web3.keccak(text="evidence"),
        Web3.keccak(text="payproof"),
        0,
        False,
    )
    tx = reputation.functions.submitFeedback(agent_id, fb, b"").build_transaction(
        {"from": acct.address, "nonce": w3.eth.get_transaction_count(acct.address), "gas": 900_000}
    )
    signed = acct.sign_transaction(tx)
    w3.eth.wait_for_transaction_receipt(w3.eth.send_raw_transaction(signed.raw_transaction))
    agg = reputation.functions.aggregateScore(agent_id).call()
    print("Aggregate score:", agg)

    # validation request/response
    req_uri = "ipfs://validation/request"
    stage = "stage-1"
    tx = validation.functions.validationRequest(
        acct.address, agent_id, req_uri, Web3.keccak(text="req"), stage
    ).build_transaction(
        {"from": acct.address, "nonce": w3.eth.get_transaction_count(acct.address), "gas": 600_000}
    )
    signed = acct.sign_transaction(tx)
    req_receipt = w3.eth.wait_for_transaction_receipt(w3.eth.send_raw_transaction(signed.raw_transaction))
    req_hash = validation.events.ValidationRequested().process_receipt(req_receipt)[0]["args"]["requestHash"]

    tx = validation.functions.validationResponse(
        req_hash,
        92,
        stage,
        "ipfs://validation/resp",
        Web3.keccak(text="resp"),
        Web3.to_bytes(text="pass").ljust(32, b"\x00"),
        Web3.keccak(text="payproof2")
    ).build_transaction(
        {"from": acct.address, "nonce": w3.eth.get_transaction_count(acct.address), "gas": 600_000}
    )
    signed = acct.sign_transaction(tx)
    w3.eth.wait_for_transaction_receipt(w3.eth.send_raw_transaction(signed.raw_transaction))

    resp = validation.functions.getResponse(req_hash).call()
    print("Validation response:", resp)


if __name__ == "__main__":
    main()
