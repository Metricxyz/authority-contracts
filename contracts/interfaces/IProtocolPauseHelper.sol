// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

/// @title IProtocolPauseHelper
/// @notice Batched protocol pause transitions on factory pools, gated by independent pauser and unpauser whitelists.
/// @dev Whitelist mutators are gated by `requiresAuth`; being owner or authority-approved does not grant pause rights.
interface IProtocolPauseHelper {
  // ============ Events ============

  event PauserUpdated(address indexed account, bool allowed);
  event UnpauserUpdated(address indexed account, bool allowed);

  // ============ Errors ============

  error UnknownPool();
  error NotPauser();
  error NotUnpauser();

  // ============ Views ============

  function isPauser(address account) external view returns (bool);

  function isUnpauser(address account) external view returns (bool);

  // ============ Whitelist management ============

  function setPauser(address account, bool allowed) external;

  function setUnpauser(address account, bool allowed) external;

  // ============ Pause transitions ============

  /// @notice Move `pools` to protocol pause level `2`. Callable only by whitelisted pausers.
  /// @dev Skips pools already protocol paused; reverts on any address the factory does not recognize.
  function protocolPausePools(address[] calldata pools) external;

  /// @notice Move protocol-paused `pools` back to admin pause level `1`. Callable only by whitelisted unpausers.
  /// @dev Skips pools not protocol paused; reverts on any address the factory does not recognize.
  function protocolUnpausePools(address[] calldata pools) external;
}
