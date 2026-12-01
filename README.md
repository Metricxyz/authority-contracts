# Metric Authority

Authority contracts and authorized contract helpers for Metric OMM.

- **Authority contracts:** [`RolesAuthority`](contracts/RolesAuthority.sol), derived from Solmate with two-step ownership, manages permissions for restricted contract actions.
- **Authorized contract helpers:** contracts granted permissions through the authority to perform specific Metric OMM operations.

## Pool helper

[`ImmutableAppPoolHelper`](contracts/helpers/ImmutableAppPoolHelper.sol) provides:

- `createPool`: creates a pool and atomically overrides its bid/ask/reference asymmetry.
- `setPoolBidAskRefAsymmetryX8`: updates an existing pool, callable only by its current admin.

Both require a registered pool permanently bound to a provider recognized by the APP factory. APP parameters may remain mutable.

The helper uses hardcoded factory addresses and takes no constructor arguments. Verify those addresses on the target chain and authorize the helper for the factory’s `setPoolBidAskRefAsymmetryX8(address,uint16)`.

Creation parameters must satisfy the factory’s initial asymmetry cap; the subsequent override may exceed it. Zero is rejected; `65535` disables the asymmetry check.

## Protocol pause helper

[`ProtocolPauseHelper`](contracts/helpers/ProtocolPauseHelper.sol) provides:

- `protocolPausePools`: moves pools to protocol pause (level 2), callable only by whitelisted pausers. Pools already at level 2 are skipped.
- `protocolUnpausePools`: moves protocol-paused pools back to admin pause (level 1), callable only by whitelisted unpausers. Other pools are skipped; full resume still requires the pool admin.
- `setPauser` / `setUnpauser`: manage the two independent whitelists, callable by the owner or callers the authority permits.

Every batched address must be a factory pool. Owner and authority permissions do not grant pause rights; add the account to a whitelist instead.

The helper hardcodes the factory, its initial owner (the Governor Safe) and its authority (`RolesAuthority`), and takes no constructor arguments, so its address is identical across chains. Verify those addresses on the target chain and authorize the helper for the factory’s `protocolPausePool(address)` and `protocolUnpausePool(address)`.

## Development

Dependencies are Git submodules: [`pool-contracts`](https://github.com/Metricxyz/pool-contracts) (imported as `@metric-core`), [`oracle-contracts`](https://github.com/Metricxyz/oracle-contracts) (imported as `@smart-contracts-poc`), and Solmate v6. Periphery imports use this repository's existing OpenZeppelin dependency through the shared remapping.

```sh
git submodule update --init --recursive
forge build
forge test
forge fmt --check
```

## Deployment

Set `ALCHEMY_API_KEY` in `.env`. Salt and owner settings are in [DeployConfig.sol](DeployConfig.sol); zero owner uses the signer.

```sh
DEPLOYER=$(cast wallet address --account deployer)
forge script script/DeployAuthority.s.sol:DeployAuthority --account deployer --sender "$DEPLOYER" --rpc-url base
forge script script/DeployImmutableAppPoolHelper.s.sol:DeployImmutableAppPoolHelper --account deployer --sender "$DEPLOYER" --rpc-url base
forge script script/DeployProtocolPauseHelper.s.sol:DeployProtocolPauseHelper --account deployer --sender "$DEPLOYER" --rpc-url base
```

Replace `base` with your chain alias. Add `--broadcast --slow` to deploy; otherwise commands simulate. Permissions and factory attachment are managed separately.

## License

Multi-licensed; the SPDX header on each file is authoritative.

- **AGPL-3.0-only** ([`licenses/AGPL_LICENSE`](licenses/AGPL_LICENSE)): [`RolesAuthority.sol`](contracts/RolesAuthority.sol), derived from Solmate.
- **MIT** ([`licenses/MIT_LICENSE`](licenses/MIT_LICENSE)): everything else.
