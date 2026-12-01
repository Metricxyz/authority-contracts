// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

import {Test} from "forge-std/Test.sol";
import {ImmutableAppPoolHelper} from "../contracts/helpers/ImmutableAppPoolHelper.sol";
import {MetricOmmPoolFactory} from "@metric-core/MetricOmmPoolFactory.sol";
import {MetricOmmPoolDeployer} from "@metric-core/MetricOmmPoolDeployer.sol";
import {IMetricOmmPoolFactory} from "@metric-core/interfaces/IMetricOmmPoolFactory/IMetricOmmPoolFactory.sol";
import {IMetricOmmPoolFactoryOwner} from "@metric-core/interfaces/IMetricOmmPoolFactory/IMetricOmmPoolFactoryOwner.sol";
import {IMetricOmmPool} from "@metric-core/interfaces/IMetricOmmPool/IMetricOmmPool.sol";
import {PoolParameters} from "@metric-core/types/FactoryOperation.sol";
import {PoolStateLibrary} from "@metric-core/libraries/PoolStateLibrary.sol";
import {Auth, Authority} from "@metric-core/auth/Auth.sol";
import {AnchoredProviderFactory} from "@smart-contracts-poc/AnchoredProviderFactory.sol";
import {AnchoredPriceProvider} from "@smart-contracts-poc/AnchoredPriceProvider.sol";
import {IAnchoredProviderFactory} from "@smart-contracts-poc/interfaces/IAnchoredProviderFactory.sol";
import {MockERC20} from "./mocks/MockERC20.sol";

contract HelperAuthority is Authority {
  address private immutable helper;
  address private immutable factory;

  constructor(address helper_, address factory_) {
    helper = helper_;
    factory = factory_;
  }

  function canCall(address user, address target, bytes4 selector) external view returns (bool) {
    return
      user == helper && target == factory && selector == IMetricOmmPoolFactoryOwner.setPoolBidAskRefAsymmetryX8.selector;
  }
}

contract ImmutableAppPoolHelperTest is Test {
  bytes32 private constant FEED = keccak256("feed");
  bytes32 private constant CLASS = keccak256("class");
  address private constant ORACLE = address(0x1234);
  address private constant ADMIN = address(0xA11CE);
  address private constant STRANGER = address(0xB0B);

  MetricOmmPoolFactory private factory;
  AnchoredProviderFactory private appFactory;
  ImmutableAppPoolHelper private helper;
  address private token0;
  address private token1;
  address private provider;

  function setUp() public {
    token0 = address(new MockERC20("Token A", "A", 18));
    token1 = address(new MockERC20("Token B", "B", 18));
    if (token0 > token1) (token0, token1) = (token1, token0);
    helper = new ImmutableAppPoolHelper();
    deployCodeTo(
      "MetricOmmPoolFactory.sol:MetricOmmPoolFactory",
      abi.encode(address(this), address(this), uint24(0), uint24(0), uint16(100)),
      address(helper.POOL_FACTORY())
    );
    factory = MetricOmmPoolFactory(payable(address(helper.POOL_FACTORY())));
    factory.setPoolDeployer(address(new MetricOmmPoolDeployer(address(factory))));
    deployCodeTo(
      "AnchoredProviderFactory.sol:AnchoredProviderFactory", abi.encode(address(this)), address(helper.APP_FACTORY())
    );
    appFactory = helper.APP_FACTORY();
    _configureAppFactory(appFactory);
    provider = _createProvider(appFactory, false);
    factory.setAuthority(new HelperAuthority(address(helper), address(factory)));
  }

  function test_createPoolOverridesCreationCapAndPreservesAdmin() public {
    vm.prank(STRANGER);
    address pool = helper.createPool(_params(provider), type(uint16).max);

    assertTrue(factory.isPool(pool));
    assertEq(factory.poolAdmin(pool), ADMIN);
    assertEq(IMetricOmmPool(pool).getImmutables().immutablePriceProvider, provider);
    assertEq(_asymmetry(pool), type(uint16).max);
  }

  function test_createPoolRejectsMutableBindingAndRollsBack() public {
    PoolParameters memory params = _params(provider);
    params.priceProviderTimelock = 1 days;
    vm.expectRevert(ImmutableAppPoolHelper.MutablePoolPriceProvider.selector);
    helper.createPool(params, 500);
    assertEq(factory.nextPoolIdx(), 1);
    assertEq(factory.idxToPool(1), address(0));
    assertTrue(factory.isPool(factory.createPool(params)));
  }

  function test_createPoolRejectsOtherAppFactory() public {
    address foreignProvider = _createProvider(_newAppFactory(), false);
    vm.expectRevert(ImmutableAppPoolHelper.UnrecognizedPriceProvider.selector);
    helper.createPool(_params(foreignProvider), 500);
    assertEq(factory.nextPoolIdx(), 1);
  }

  function test_createPoolRollsBackWhenHelperIsNotAuthorized() public {
    factory.setAuthority(Authority(address(0)));
    vm.expectRevert(Auth.Auth_Unauthorized.selector);
    helper.createPool(_params(provider), 500);
    assertEq(factory.nextPoolIdx(), 1);
    factory.setAuthority(new HelperAuthority(address(helper), address(factory)));
    assertTrue(factory.isPool(helper.createPool(_params(provider), 500)));
  }

  function test_createPoolRollsBackWhenOverrideIsZero() public {
    vm.expectRevert(IMetricOmmPoolFactory.BidAskRefAsymmetryTooLow.selector);
    helper.createPool(_params(provider), 0);
    assertEq(factory.nextPoolIdx(), 1);
  }

  function test_createPoolStillEnforcesCreationCap() public {
    PoolParameters memory params = _params(provider);
    params.bidAskRefAsymmetryX8 = 101;
    vm.expectRevert(IMetricOmmPoolFactory.BidAskRefAsymmetryTooHigh.selector);
    helper.createPool(params, 500);
    assertEq(factory.nextPoolIdx(), 1);
  }

  function testFuzz_adminCanUpdateExistingPool(uint16 value) public {
    vm.assume(value != 0);
    address pool = factory.createPool(_params(provider));
    vm.prank(ADMIN);
    helper.setPoolBidAskRefAsymmetryX8(pool, value);
    assertEq(_asymmetry(pool), value);
  }

  function test_updateRejectsNonAdmin() public {
    address pool = factory.createPool(_params(provider));
    vm.prank(STRANGER);
    vm.expectRevert(ImmutableAppPoolHelper.NotPoolAdmin.selector);
    helper.setPoolBidAskRefAsymmetryX8(pool, 500);
    assertEq(_asymmetry(pool), 100);
  }

  function test_updateUsesCurrentAdminAfterTransfer() public {
    address pool = factory.createPool(_params(provider));
    vm.prank(ADMIN);
    factory.proposePoolAdminTransfer(pool, STRANGER);
    vm.prank(STRANGER);
    factory.acceptPoolAdmin(pool);
    vm.prank(ADMIN);
    vm.expectRevert(ImmutableAppPoolHelper.NotPoolAdmin.selector);
    helper.setPoolBidAskRefAsymmetryX8(pool, 500);
    vm.prank(STRANGER);
    helper.setPoolBidAskRefAsymmetryX8(pool, 500);
    assertEq(_asymmetry(pool), 500);
  }

  function test_updateRejectsMutableBinding() public {
    PoolParameters memory params = _params(provider);
    params.priceProviderTimelock = 1 days;
    address pool = factory.createPool(params);
    vm.prank(ADMIN);
    vm.expectRevert(ImmutableAppPoolHelper.MutablePoolPriceProvider.selector);
    helper.setPoolBidAskRefAsymmetryX8(pool, 500);
    assertEq(_asymmetry(pool), 100);
  }

  function test_updateRejectsOtherAppFactory() public {
    address pool = factory.createPool(_params(_createProvider(_newAppFactory(), false)));
    vm.prank(ADMIN);
    vm.expectRevert(ImmutableAppPoolHelper.UnrecognizedPriceProvider.selector);
    helper.setPoolBidAskRefAsymmetryX8(pool, 500);
    assertEq(_asymmetry(pool), 100);
  }

  function test_updateRejectsUnknownPool() public {
    vm.prank(ADMIN);
    vm.expectRevert(ImmutableAppPoolHelper.UnknownPool.selector);
    helper.setPoolBidAskRefAsymmetryX8(address(0xFADE), 500);
  }

  function test_updateRejectsZeroAndLeavesPoolUnchanged() public {
    address pool = factory.createPool(_params(provider));
    vm.prank(ADMIN);
    vm.expectRevert(IMetricOmmPoolFactory.BidAskRefAsymmetryTooLow.selector);
    helper.setPoolBidAskRefAsymmetryX8(pool, 0);
    assertEq(_asymmetry(pool), 100);
  }

  function test_updateRejectsRevokedHelperPermission() public {
    address pool = factory.createPool(_params(provider));
    factory.setAuthority(Authority(address(0)));
    vm.prank(ADMIN);
    vm.expectRevert(Auth.Auth_Unauthorized.selector);
    helper.setPoolBidAskRefAsymmetryX8(pool, 500);
    assertEq(_asymmetry(pool), 100);
  }

  function test_factoryAddressesMatchDeploymentConfiguration() public view {
    assertEq(address(helper.POOL_FACTORY()), 0x2a53833cc95548cf52c7b159110e22D3a9018f32);
    assertEq(address(helper.APP_FACTORY()), 0xa18ac3d0E2622C9d53C08967DE04bDb232480f22);
  }


  function _newAppFactory() private returns (AnchoredProviderFactory result) {
    result = new AnchoredProviderFactory(address(this));
    _configureAppFactory(result);
  }

  function _configureAppFactory(AnchoredProviderFactory result) private {
    result.addOracle(ORACLE);
    result.setEnvelope(
      CLASS,
      IAnchoredProviderFactory.Envelope({
        minMarginMin: 1e13, minMarginMax: 1e15, stalenessMin: 1, stalenessMax: 60, spreadMultMax: 1e18, exists: true
      })
    );
    result.setFeedClass(FEED, CLASS);
  }

  function _createProvider(AnchoredProviderFactory sourceFactory, bool mutableParams) private returns (address) {
    return sourceFactory.createAnchoredProvider(
      ORACLE, FEED, bytes32(0), 1e14, 60, 1e18, mutableParams, 0, token0, token1, _initialConfig()
    );
  }

  function _initialConfig() private pure returns (IAnchoredProviderFactory.InitialConfig memory) {
    return IAnchoredProviderFactory.InitialConfig({
      source: address(0), baseMaxStaleness: 60, quoteMaxStaleness: 60, baseSpreadMult: 1e18, quoteSpreadMult: 1e18
    });
  }

  function _params(address priceProvider) private view returns (PoolParameters memory params) {
    params.token0 = token0;
    params.token1 = token1;
    params.priceProvider = priceProvider;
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
  }

  function _asymmetry(address pool) private view returns (uint16 value) {
    (,,,,,, value) = PoolStateLibrary._slot0(pool);
  }
}
