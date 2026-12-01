// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

import {Test} from "forge-std/Test.sol";
import {ProtocolPauseHelper, POOL_FACTORY} from "../contracts/helpers/ProtocolPauseHelper.sol";
import {IProtocolPauseHelper} from "../contracts/interfaces/IProtocolPauseHelper.sol";
import {MetricOmmPoolFactory} from "@metric-core/MetricOmmPoolFactory.sol";
import {MetricOmmPoolDeployer} from "@metric-core/MetricOmmPoolDeployer.sol";
import {IMetricOmmPoolFactoryOwner} from "@metric-core/interfaces/IMetricOmmPoolFactory/IMetricOmmPoolFactoryOwner.sol";
import {PoolParameters} from "@metric-core/types/FactoryOperation.sol";
import {PoolStateLibrary} from "@metric-core/libraries/PoolStateLibrary.sol";
import {Authority} from "@metric-core/auth/Auth.sol";
import {MockERC20} from "./mocks/MockERC20.sol";

contract PauseHelperAuthority is Authority {
  address private immutable helper;
  address private immutable factory;

  constructor(address helper_, address factory_) {
    helper = helper_;
    factory = factory_;
  }

  function canCall(address user, address target, bytes4 selector) external view returns (bool) {
    return user == helper && target == factory
      && (selector == IMetricOmmPoolFactoryOwner.protocolPausePool.selector
        || selector == IMetricOmmPoolFactoryOwner.protocolUnpausePool.selector);
  }
}

contract TokenPairProvider {
  address public immutable token0;
  address public immutable token1;

  constructor(address token0_, address token1_) {
    token0 = token0_;
    token1 = token1_;
  }
}

contract ProtocolPauseHelperTest is Test {
  address private constant ADMIN = address(0xA11CE);
  address private constant PAUSER = address(0xBA05E);
  address private constant UNPAUSER = address(0x5E1EA5E);

  MetricOmmPoolFactory private factory;
  ProtocolPauseHelper private helper;
  address private token0;
  address private token1;
  address private provider;

  function setUp() public {
    token0 = address(new MockERC20("Token A", "A", 18));
    token1 = address(new MockERC20("Token B", "B", 18));
    if (token0 > token1) (token0, token1) = (token1, token0);
    provider = address(new TokenPairProvider(token0, token1));
    helper = new ProtocolPauseHelper();
    deployCodeTo(
      "MetricOmmPoolFactory.sol:MetricOmmPoolFactory",
      abi.encode(address(this), address(this), uint24(0), uint24(0), uint16(100)),
      address(POOL_FACTORY)
    );
    factory = MetricOmmPoolFactory(payable(address(POOL_FACTORY)));
    factory.setPoolDeployer(address(new MetricOmmPoolDeployer(address(factory))));
    factory.setAuthority(new PauseHelperAuthority(address(helper), address(factory)));
    vm.startPrank(helper.owner());
    helper.setPauser(PAUSER, true);
    helper.setUnpauser(UNPAUSER, true);
    vm.stopPrank();
  }

  function test_pauseMovesActiveAndAdminPausedPoolsAndSkipsProtocolPaused() public {
    address active = _createPool();
    address adminPaused = _createPoolAtLevel(1);
    address protocolPaused = _createPoolAtLevel(2);

    vm.prank(PAUSER);
    helper.protocolPausePools(_pools(active, adminPaused, protocolPaused, active));

    assertEq(_pauseLevel(active), 2);
    assertEq(_pauseLevel(adminPaused), 2);
    assertEq(_pauseLevel(protocolPaused), 2);
  }

  function test_unpauseReleasesOnlyProtocolPausedPoolsToAdminPause() public {
    address active = _createPool();
    address adminPaused = _createPoolAtLevel(1);
    address protocolPaused = _createPoolAtLevel(2);

    vm.prank(UNPAUSER);
    helper.protocolUnpausePools(_pools(active, adminPaused, protocolPaused, protocolPaused));

    assertEq(_pauseLevel(active), 0);
    assertEq(_pauseLevel(adminPaused), 1);
    assertEq(_pauseLevel(protocolPaused), 1);
  }

  function test_eachWhitelistGrantsOnlyItsOwnDirection() public {
    address active = _createPool();
    address protocolPaused = _createPoolAtLevel(2);

    vm.prank(UNPAUSER);
    vm.expectRevert(IProtocolPauseHelper.NotPauser.selector);
    helper.protocolPausePools(_pools(active));

    vm.prank(PAUSER);
    vm.expectRevert(IProtocolPauseHelper.NotUnpauser.selector);
    helper.protocolUnpausePools(_pools(protocolPaused));

    assertEq(_pauseLevel(active), 0);
    assertEq(_pauseLevel(protocolPaused), 2);
  }

  function test_ownerWithoutWhitelistCannotPause() public {
    address active = _createPool();
    vm.prank(helper.owner());
    vm.expectRevert(IProtocolPauseHelper.NotPauser.selector);
    helper.protocolPausePools(_pools(active));
    assertEq(_pauseLevel(active), 0);
  }

  function test_unknownPoolRevertsWholeBatch() public {
    address active = _createPool();
    vm.prank(PAUSER);
    vm.expectRevert(IProtocolPauseHelper.UnknownPool.selector);
    helper.protocolPausePools(_pools(active, address(0xFADE)));
    assertEq(_pauseLevel(active), 0);
  }

  function _createPoolAtLevel(uint8 level) private returns (address pool) {
    pool = _createPool();
    vm.prank(ADMIN);
    factory.pausePool(pool);
    if (level == 2) factory.protocolPausePool(pool);
  }

  function _createPool() private returns (address) {
    PoolParameters memory params;
    params.token0 = token0;
    params.token1 = token1;
    params.priceProvider = provider;
    params.priceProviderTimelock = type(uint256).max;
    params.admin = ADMIN;
    params.adminFeeDestination = ADMIN;
    params.initialScaledAmount0PerE18Shares = 1e18;
    params.initialScaledAmount1PerE18Shares = 1e18;
    params.minimalOperationalLiquidity = 1e6;
    params.nonNegativeBinDataArray = new uint256[](1);
    params.nonNegativeBinDataArray[0] = 100;
    params.negativeBinDataArray = new uint256[](1);
    params.negativeBinDataArray[0] = 100;
    params.bidAskRefAsymmetryX8 = 100;
    params.salt = bytes32(factory.nextPoolIdx());
    return factory.createPool(params);
  }

  function _pauseLevel(address pool) private view returns (uint8 level) {
    (level,,,,,,) = PoolStateLibrary._slot0(pool);
  }

  function _pools(address a) private pure returns (address[] memory pools) {
    pools = new address[](1);
    pools[0] = a;
  }

  function _pools(address a, address b) private pure returns (address[] memory pools) {
    pools = new address[](2);
    (pools[0], pools[1]) = (a, b);
  }

  function _pools(address a, address b, address c, address d) private pure returns (address[] memory pools) {
    pools = new address[](4);
    (pools[0], pools[1], pools[2], pools[3]) = (a, b, c, d);
  }
}
