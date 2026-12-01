// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

import {Test} from "forge-std/Test.sol";
import {RolesAuthority} from "../contracts/RolesAuthority.sol";
import {Auth, Authority} from "@metric-core/auth/Auth.sol";

contract RolesAuthorityTest is Test {
  function test_ownershipTransferRequiresAcceptanceAndPreservesRoles() public {
    RolesAuthority authority = new RolesAuthority(address(this), Authority(address(0)));
    address nextOwner = address(0xA11CE);
    address user = address(0xB0B);
    address target = address(0xCAFE);
    bytes4 selector = bytes4(keccak256("execute()"));
    authority.setUserRole(user, 1, true);
    authority.setRoleCapability(1, target, selector, true);

    authority.transferOwnership(nextOwner);
    assertEq(authority.owner(), address(this));
    assertEq(authority.pendingOwner(), nextOwner);

    vm.prank(nextOwner);
    vm.expectRevert(Auth.Auth_Unauthorized.selector);
    authority.setUserRole(user, 1, false);

    vm.prank(user);
    vm.expectRevert(Auth.Auth_Unauthorized.selector);
    authority.acceptOwnership();

    vm.prank(nextOwner);
    authority.acceptOwnership();
    assertEq(authority.owner(), nextOwner);
    assertEq(authority.pendingOwner(), address(0));
    assertTrue(authority.canCall(user, target, selector));

    vm.expectRevert(Auth.Auth_Unauthorized.selector);
    authority.setUserRole(user, 1, false);
    vm.prank(nextOwner);
    authority.setUserRole(user, 1, false);
    assertFalse(authority.canCall(user, target, selector));
  }

  function test_delegatedRolesCannotTransferOwnershipOrReplaceAuthority() public {
    RolesAuthority authority = new RolesAuthority(address(this), Authority(address(0)));
    address delegate = address(0xB0B);
    authority.setAuthority(authority);
    authority.setUserRole(delegate, 1, true);
    authority.setRoleCapability(1, address(authority), Auth.transferOwnership.selector, true);
    authority.setRoleCapability(1, address(authority), Auth.setAuthority.selector, true);

    vm.startPrank(delegate);
    vm.expectRevert(Auth.Auth_Unauthorized.selector);
    authority.transferOwnership(delegate);
    vm.expectRevert(Auth.Auth_Unauthorized.selector);
    authority.setAuthority(Authority(address(0)));
    vm.stopPrank();
  }
}
