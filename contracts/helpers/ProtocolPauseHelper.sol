// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

import {Auth, Authority} from "@metric-core/auth/Auth.sol";
import {Auth2Step} from "@metric-core/auth/Auth2Step.sol";
import {IMetricOmmPoolFactory} from "@metric-core/interfaces/IMetricOmmPoolFactory/IMetricOmmPoolFactory.sol";
import {PoolStateLibrary} from "@metric-core/libraries/PoolStateLibrary.sol";
import {IProtocolPauseHelper} from "../interfaces/IProtocolPauseHelper.sol";

IMetricOmmPoolFactory constant POOL_FACTORY = IMetricOmmPoolFactory(0x2a53833cc95548cf52c7b159110e22D3a9018f32);
address constant INITIAL_OWNER = 0xa082C768B1C40f5e980b75959D85cF245AFF0FAE;
Authority constant INITIAL_AUTHORITY = Authority(0x032a22958EE9277eCce675E04e8302B85224a1B0);
uint8 constant PROTOCOL_PAUSED = 2;

/// @notice Lets separately whitelisted pausers and unpausers batch protocol pause transitions on factory pools.
/// @dev Requires factory authority for protocolPausePool and protocolUnpausePool.
contract ProtocolPauseHelper is IProtocolPauseHelper, Auth2Step {
  mapping(address => bool) public isPauser;
  mapping(address => bool) public isUnpauser;

  constructor() Auth(INITIAL_OWNER, INITIAL_AUTHORITY) {}

  /// @inheritdoc IProtocolPauseHelper
  function setPauser(address account, bool allowed) external requiresAuth {
    isPauser[account] = allowed;
    emit PauserUpdated(account, allowed);
  }

  /// @inheritdoc IProtocolPauseHelper
  function setUnpauser(address account, bool allowed) external requiresAuth {
    isUnpauser[account] = allowed;
    emit UnpauserUpdated(account, allowed);
  }

  /// @inheritdoc IProtocolPauseHelper
  function protocolPausePools(address[] calldata pools) external {
    if (!isPauser[msg.sender]) revert NotPauser();
    for (uint256 i; i < pools.length; ++i) {
      if (_registeredPoolPauseLevel(pools[i]) != PROTOCOL_PAUSED) POOL_FACTORY.protocolPausePool(pools[i]);
    }
  }

  /// @inheritdoc IProtocolPauseHelper
  function protocolUnpausePools(address[] calldata pools) external {
    if (!isUnpauser[msg.sender]) revert NotUnpauser();
    for (uint256 i; i < pools.length; ++i) {
      if (_registeredPoolPauseLevel(pools[i]) == PROTOCOL_PAUSED) POOL_FACTORY.protocolUnpausePool(pools[i]);
    }
  }

  function _registeredPoolPauseLevel(address pool) private view returns (uint8 level) {
    if (!POOL_FACTORY.isPool(pool)) revert UnknownPool();
    (level,,,,,,) = PoolStateLibrary._slot0(pool);
  }
}
