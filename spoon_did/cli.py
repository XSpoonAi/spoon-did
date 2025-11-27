"""spoon-did CLI entry point."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Optional

import click

from spoon_ai.identity import DIDResolver
from spoon_ai.identity.config_loader import load_clients
from spoon_ai.identity.utils import json_dumps_canonical


@click.group()
def cli() -> None:
    """Spoon DID CLI."""


def _resolve_clients(network: str, config_path: Optional[str]):
    loaded = load_clients(network=network, config_path=config_path)
    resolver = DIDResolver(loaded.erc8004, loaded.storage)
    return loaded, resolver


@cli.command()
@click.option("--network", default="ethereum.testnet", help="Network key from config.json")
@click.option("--config", help="Optional config path")
@click.option("--token-uri", required=True, help="Registration JSON URI")
@click.option("--metadata", multiple=True, type=(str, str), help="Metadata key/value pairs")
@click.option("--from", "from_address", help="Sender address")
@click.option("--gas", type=int, help="Override gas limit")
def register_agent(network, config, token_uri, metadata, from_address, gas):
    """Prepare transaction to register a new agent."""
    loaded, _ = _resolve_clients(network, config)
    metadata_pairs = [(key, value.encode()) for key, value in metadata]
    tx = loaded.erc8004.build_register_agent_tx(token_uri, metadata_pairs, from_address, gas)
    click.echo(json.dumps(tx, indent=2))
    click.echo("\nNext steps: sign and broadcast this transaction. After confirmation, update chain metadata and storage pointers using spoon-did commands.")


@cli.command()
@click.argument("did")
@click.option("--network", default="ethereum.testnet")
@click.option("--config", help="Optional config path")
def resolve(did, network, config):
    """Resolve DID document and print JSON."""
    _, resolver = _resolve_clients(network, config)
    result = resolver.resolve(did)
    click.echo(json.dumps(result.dict(by_alias=True), indent=2))


@cli.command()
@click.argument("did")
@click.option("--network", default="ethereum.testnet")
@click.option("--config", help="Optional config path")
def metadata(did, network, config):
    """Fetch on-chain metadata only."""
    loaded, _ = _resolve_clients(network, config)
    data = loaded.erc8004.resolve_metadata(did)
    click.echo(json.dumps(data, indent=2))


@cli.command("publish-did")
@click.argument("did-json", type=click.Path(exists=True, dir_okay=False))
@click.argument("card-json", type=click.Path(exists=True, dir_okay=False))
@click.option("--agent-id", required=True)
@click.option("--network", default="ethereum.testnet")
@click.option("--config", help="Optional config path")
def publish_did(did_json, card_json, agent_id, network, config):
    """Publish DID document and agent card to storage."""
    loaded, _ = _resolve_clients(network, config)
    did_doc = json.loads(Path(did_json).read_text())
    card_doc = json.loads(Path(card_json).read_text())
    did_res, card_res = loaded.storage.publish_did_document(agent_id, did_doc, card_doc)
    click.echo(json.dumps({
        "did": did_res.__dict__,
        "card": card_res.__dict__,
    }, indent=2))


@cli.command("give-feedback")
@click.argument("did")
@click.option("--network", default="ethereum.testnet")
@click.option("--config", help="Optional config path")
@click.option("--score", required=True, type=int, help="0-100 feedback score")
@click.option("--tag1", default="", help="tag1 bytes32 hex or text")
@click.option("--tag2", default="", help="tag2 bytes32 hex or text")
@click.option("--fileuri", default="", help="Evidence URI (IPFS/NeoFS)")
@click.option("--filehash", default="", help="32-byte hex hash of evidence")
@click.option("--index-limit", default=10, type=int, help="Max feedback index allowed by auth")
@click.option("--expiry-seconds", default=3600, type=int, help="Auth validity window in seconds from now")
def give_feedback_cmd(did, network, config, score, tag1, tag2, fileuri, filehash, index_limit, expiry_seconds):
    """Submit ERC8004 feedback with feedbackAuth built locally."""
    loaded, _ = _resolve_clients(network, config)
    tag1_b = bytes.fromhex(tag1[2:]) if tag1.startswith("0x") else tag1.encode() or b""
    tag2_b = bytes.fromhex(tag2[2:]) if tag2.startswith("0x") else tag2.encode() or b""
    filehash_b = bytes.fromhex(filehash[2:]) if filehash.startswith("0x") else (b"\x00" * 32 if not filehash else bytes.fromhex(filehash))
    expiry = int(loaded.erc8004.w3.eth.get_block("latest")["timestamp"]) + expiry_seconds
    tx_hash = loaded.erc8004.give_feedback(
        did,
        score,
        tag1=tag1_b.ljust(32, b"\x00")[:32],
        tag2=tag2_b.ljust(32, b"\x00")[:32],
        fileuri=fileuri,
        filehash=filehash_b,
        index_limit=index_limit,
        expiry=expiry
    )
    click.echo(tx_hash)


@cli.command("validation-request")
@click.argument("did")
@click.option("--validator", required=True, help="Validator address")
@click.option("--request-uri", required=True, help="URI describing the validation task")
@click.option("--request-hash", default="", help="Optional precomputed request hash (0x...)")
@click.option("--network", default="ethereum.testnet")
@click.option("--config", help="Optional config path")
def validation_request_cmd(did, validator, request_uri, request_hash, network, config):
    """Create a validation request."""
    loaded, _ = _resolve_clients(network, config)
    req_hash_bytes = bytes.fromhex(request_hash[2:]) if request_hash.startswith("0x") and len(request_hash) > 2 else None
    tx_hash, used_hash = loaded.erc8004.validation_request(
        did,
        validator,
        request_uri,
        req_hash_bytes
    )
    click.echo(json.dumps({"tx": tx_hash, "requestHash": used_hash.hex()}, indent=2))


@cli.command("validation-response")
@click.option("--request-hash", required=True, help="Request hash (0x...)")
@click.option("--response", required=True, type=int, help="0-100 response value")
@click.option("--response-uri", default="", help="Evidence URI")
@click.option("--response-hash", default="", help="Evidence hash 32-byte hex")
@click.option("--tag", default="", help="Tag bytes32 hex or text")
@click.option("--network", default="ethereum.testnet")
@click.option("--config", help="Optional config path")
def validation_response_cmd(request_hash, response, response_uri, response_hash, tag, network, config):
    """Submit validator response for a request."""
    loaded, _ = _resolve_clients(network, config)
    req_hash_b = bytes.fromhex(request_hash[2:]) if request_hash.startswith("0x") else bytes.fromhex(request_hash)
    resp_hash_b = bytes.fromhex(response_hash[2:]) if response_hash.startswith("0x") else (b"\x00" * 32 if not response_hash else bytes.fromhex(response_hash))
    tag_b = bytes.fromhex(tag[2:]) if tag.startswith("0x") else tag.encode() or b""
    tx_hash = loaded.erc8004.validation_response(
        req_hash_b,
        response,
        response_uri,
        resp_hash_b,
        tag_b.ljust(32, b"\x00")[:32]
    )
    click.echo(tx_hash)


@cli.command("feedback")
@click.argument("agent-id", type=int)
@click.option("--score", required=True, type=int)
@click.option("--file-uri", required=True)
@click.option("--file-hash", required=True)
@click.option("--network", default="ethereum.testnet")
@click.option("--config", help="Optional config path")
@click.option("--from", "from_address", help="Sender address")
@click.option("--gas", type=int, help="Gas override")
def give_feedback(agent_id, score, file_uri, file_hash, network, config, from_address, gas):
    """Prepare transaction to submit reputation feedback."""
    loaded, _ = _resolve_clients(network, config)
    tx = loaded.erc8004.build_submit_feedback_tx(
        agent_id=agent_id,
        score=score,
        file_uri=file_uri,
        file_hash=file_hash,
        from_address=from_address,
        gas=gas,
    )
    click.echo(json.dumps(tx, indent=2))


@cli.command("validation-request")
@click.argument("agent-id", type=int)
@click.option("--validator", required=True)
@click.option("--request-uri", required=True)
@click.option("--request-hash", default="")
@click.option("--stage", default="soft")
@click.option("--network", default="ethereum.testnet")
@click.option("--config", help="Optional config path")
@click.option("--from", "from_address", help="Sender address")
@click.option("--gas", type=int, help="Gas override")
def validation_request(agent_id, validator, request_uri, request_hash, stage, network, config, from_address, gas):
    """Prepare transaction to submit a validation request."""
    loaded, _ = _resolve_clients(network, config)
    tx = loaded.erc8004.build_validation_request_tx(
        validator=validator,
        agent_id=agent_id,
        request_uri=request_uri,
        request_hash=request_hash,
        stage=stage,
        from_address=from_address,
        gas=gas,
    )
    click.echo(json.dumps(tx, indent=2))


@cli.command("validation-response")
@click.argument("request-hash")
@click.option("--response", required=True, type=int)
@click.option("--stage", default="hard")
@click.option("--response-uri", default="")
@click.option("--response-hash", default="")
@click.option("--tag", default="")
@click.option("--network", default="ethereum.testnet")
@click.option("--config", help="Optional config path")
@click.option("--from", "from_address", help="Sender address")
@click.option("--gas", type=int, help="Gas override")
def validation_response(request_hash, response, stage, response_uri, response_hash, tag, network, config, from_address, gas):
    """Prepare transaction to respond to a validation request."""
    loaded, _ = _resolve_clients(network, config)
    tx = loaded.erc8004.build_validation_response_tx(
        request_hash=request_hash,
        response=response,
        stage=stage,
        response_uri=response_uri,
        response_hash=response_hash,
        tag=tag,
        from_address=from_address,
        gas=gas,
    )
    click.echo(json.dumps(tx, indent=2))


if __name__ == "__main__":
    cli()
