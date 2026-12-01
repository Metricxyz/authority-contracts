// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

import {Script, console2} from "forge-std/Script.sol";
import {RolesAuthority} from "../contracts/RolesAuthority.sol";
import {Authority} from "@metric-core/auth/Auth.sol";
import {DeployConfig} from "../DeployConfig.sol";

contract DeployAuthority is Script {
  function run() external {
    vm.startBroadcast();
    RolesAuthority authority = new RolesAuthority{salt: DeployConfig.DEPLOY_SALT_FAMILY}(
      DeployConfig.orSigner(DeployConfig.DEFAULT_OWNER, msg.sender), Authority(address(0))
    );
    vm.stopBroadcast();
    console2.log("RolesAuthority", address(authority));
  }
}
