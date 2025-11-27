"""
Local end-to-end ERC-8004 demo using Python + web3.py

Prerequisites:
- Run a local anvil node: `PATH=$HOME/.foundry/bin:$PATH anvil -p 8545`
- Compile contracts: `cd spoon-did/contracts && forge build`
- web3.py installed: `pip install web3`

What it does:
1) Deploy SpoonIdentityRegistry, SpoonReputationRegistry, SpoonValidationRegistry
2) Register one agent (agentId = 1)
3) Submit feedback (score=90)
4) Submit validation request/response (response=95)
5) Print on-chain results
"""

import json
from pathlib import Path
from web3 import Web3


RPC = "http://127.0.0.1:8545"
# anvil default first account
PRIVATE_KEY = "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"
CHAIN_ID = 31337

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "out"


def load_artifact(name: str):
    path = OUT / f"{name}.sol" / f"{name}.json"
    with path.open() as f:
        data = json.load(f)
    return data["abi"], data["bytecode"]["object"]


def deploy(w3: Web3, abi, bytecode, deployer, ctor_args=()):
    contract = w3.eth.contract(abi=abi, bytecode=bytecode)
    tx = contract.constructor(*ctor_args).build_transaction(
        {"from": deployer.address, "nonce": w3.eth.get_transaction_count(deployer.address), "gas": 6_000_000}
    )
    signed = deployer.sign_transaction(tx)
    tx_hash = w3.eth.send_raw_transaction(signed.raw_transaction)
    receipt = w3.eth.wait_for_transaction_receipt(tx_hash)
    return w3.eth.contract(address=receipt.contractAddress, abi=abi)


def main():
    w3 = Web3(Web3.HTTPProvider(RPC))
    acct = w3.eth.account.from_key(PRIVATE_KEY)

    id_abi, id_bytecode = load_artifact("SpoonIdentityRegistry")
    rep_abi, rep_bytecode = load_artifact("SpoonReputationRegistry")
    val_abi, val_bytecode = load_artifact("SpoonValidationRegistry")

    print("Deploying contracts...")
    identity = deploy(w3, id_abi, id_bytecode, acct, (acct.address,))
    reputation = deploy(w3, rep_abi, rep_bytecode, acct, (identity.address, acct.address))
    validation = deploy(w3, val_abi, val_bytecode, acct, (identity.address, acct.address))
    print("Identity:", identity.address)
    print("Reputation:", reputation.address)
    print("Validation:", validation.address)

    # give registrar role to deployer (already admin)
    reg_role = identity.functions.REGISTRAR_ROLE().call()
    tx = identity.functions.grantRole(reg_role, acct.address).build_transaction(
        {"from": acct.address, "nonce": w3.eth.get_transaction_count(acct.address), "gas": 500_000}
    )
    signed = acct.sign_transaction(tx)
    w3.eth.wait_for_transaction_receipt(w3.eth.send_raw_transaction(signed.raw_transaction))

    # register agent
    tx = identity.functions.register("ipfs://agentCard.json").build_transaction(
        {"from": acct.address, "nonce": w3.eth.get_transaction_count(acct.address), "gas": 800_000}
    )
    signed = acct.sign_transaction(tx)
    reg_receipt = w3.eth.wait_for_transaction_receipt(w3.eth.send_raw_transaction(signed.raw_transaction))
    agent_id = identity.events.Registered().process_receipt(reg_receipt)[0]["args"]["agentId"]
    print("Agent registered, id =", agent_id)

    # submit feedback
    fb = (
        90,  # score
        90,  # normalizedScore
        Web3.to_bytes(text="defi").ljust(32, b"\x00"),
        Web3.to_bytes(text="trade").ljust(32, b"\x00"),
        Web3.to_bytes(text="yield").ljust(32, b"\x00"),
        Web3.to_bytes(text="demo").ljust(32, b"\x00"),
        "ipfs://evidence",
        Web3.keccak(text="evidence"),
        Web3.keccak(text="payment"),
        0,  # createdAt placeholder
        False,
    )
    tx = reputation.functions.submitFeedback(agent_id, fb, b"").build_transaction(
        {"from": acct.address, "nonce": w3.eth.get_transaction_count(acct.address), "gas": 900_000}
    )
    signed = acct.sign_transaction(tx)
    w3.eth.wait_for_transaction_receipt(w3.eth.send_raw_transaction(signed.raw_transaction))
    agg = reputation.functions.aggregateScore(agent_id).call()
    print("Reputation aggregate:", agg)

    # validation request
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

    # validation response
    tx = validation.functions.validationResponse(
        req_hash,
        95,
        stage,
        "ipfs://validation/resp",
        Web3.keccak(text="resp"),
        Web3.to_bytes(text="pass").ljust(32, b"\x00"),
        Web3.keccak(text="payproof")
    ).build_transaction(
        {"from": acct.address, "nonce": w3.eth.get_transaction_count(acct.address), "gas": 600_000}
    )
    signed = acct.sign_transaction(tx)
    w3.eth.wait_for_transaction_receipt(w3.eth.send_raw_transaction(signed.raw_transaction))

    resp = validation.functions.getResponse(req_hash).call()
    print("Validation response:", resp)


if __name__ == "__main__":
    main()
