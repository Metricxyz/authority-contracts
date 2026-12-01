// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

import {Script, console2} from "forge-std/Script.sol";
import {ImmutableAppPoolHelper} from "../contracts/helpers/ImmutableAppPoolHelper.sol";
import {DeployConfig} from "../DeployConfig.sol";

contract DeployImmutableAppPoolHelper is Script {
  function run() external {
    vm.startBroadcast();
    ImmutableAppPoolHelper helper = new ImmutableAppPoolHelper{salt: DeployConfig.DEPLOY_SALT_FAMILY}();
    vm.stopBroadcast();
    console2.log("ImmutableAppPoolHelper", address(helper));
  }
}
