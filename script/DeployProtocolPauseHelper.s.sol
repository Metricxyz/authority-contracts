// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

import {Script, console2} from "forge-std/Script.sol";
import {ProtocolPauseHelper} from "../contracts/helpers/ProtocolPauseHelper.sol";
import {DeployConfig} from "../DeployConfig.sol";

contract DeployProtocolPauseHelper is Script {
  function run() external {
    vm.startBroadcast();
    ProtocolPauseHelper helper = new ProtocolPauseHelper{salt: DeployConfig.DEPLOY_SALT_FAMILY}();
    vm.stopBroadcast();
    console2.log("ProtocolPauseHelper", address(helper));
  }
}
