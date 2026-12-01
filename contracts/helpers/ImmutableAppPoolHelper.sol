// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

import {IMetricOmmPoolFactory} from "@metric-core/interfaces/IMetricOmmPoolFactory/IMetricOmmPoolFactory.sol";
import {IMetricOmmPool} from "@metric-core/interfaces/IMetricOmmPool/IMetricOmmPool.sol";
import {PoolParameters} from "@metric-core/types/FactoryOperation.sol";
import {AnchoredProviderFactory} from "@smart-contracts-poc/AnchoredProviderFactory.sol";

/// @notice Overrides pool asymmetry for permanently bound APP providers.
/// @dev Requires factory authority for setPoolBidAskRefAsymmetryX8. APP parameters may remain mutable.
contract ImmutableAppPoolHelper {
  error UnknownPool();
  error MutablePoolPriceProvider();
  error UnrecognizedPriceProvider();
  error NotPoolAdmin();

  IMetricOmmPoolFactory public constant POOL_FACTORY =
    IMetricOmmPoolFactory(0x2a53833cc95548cf52c7b159110e22D3a9018f32);
  AnchoredProviderFactory public constant APP_FACTORY =
    AnchoredProviderFactory(0xa18ac3d0E2622C9d53C08967DE04bDb232480f22);

  /// @dev params.bidAskRefAsymmetryX8 must satisfy the factory creation cap; the override is applied afterward.
  function createPool(PoolParameters calldata params, uint16 bidAskRefAsymmetryX8) external returns (address pool) {
    pool = POOL_FACTORY.createPool(params);
    _ppIsImmutableApp(pool);
    POOL_FACTORY.setPoolBidAskRefAsymmetryX8(pool, bidAskRefAsymmetryX8);
  }

  function setPoolBidAskRefAsymmetryX8(address pool, uint16 bidAskRefAsymmetryX8) external {
    _ppIsImmutableApp(pool);
    if (msg.sender != POOL_FACTORY.poolAdmin(pool)) revert NotPoolAdmin();
    POOL_FACTORY.setPoolBidAskRefAsymmetryX8(pool, bidAskRefAsymmetryX8);
  }

  function _ppIsImmutableApp(address pool) private view {
    if (!POOL_FACTORY.isPool(pool)) revert UnknownPool();
    address provider = IMetricOmmPool(pool).getImmutables().immutablePriceProvider;
    if (provider == address(0)) revert MutablePoolPriceProvider();
    if (!APP_FACTORY.isProvider(provider)) revert UnrecognizedPriceProvider();
  }
}
