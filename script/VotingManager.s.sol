// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import { Script, console } from "forge-std/Script.sol";
import { VotingManager } from "../src/VotingManager.sol";

contract VotingManagerScript is Script {
  function run() external {
    uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
    vm.startBroadcast(deployerPrivateKey);
    VotingManager votingManager = new VotingManager();
    vm.stopBroadcast();

    console.log("VotingManager deployed at:", address(votingManager));
  }
}