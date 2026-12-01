// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

library DeployConfig {
  bytes32 internal constant DEPLOY_SALT_FAMILY = keccak256(bytes("Metric Authority V1"));
  address internal constant DEFAULT_OWNER = address(0);

  /// @dev Zero selects the broadcast signer, matching metric-deploy.
  function orSigner(address configured, address signer) internal pure returns (address) {
    return configured == address(0) ? signer : configured;
  }
}
