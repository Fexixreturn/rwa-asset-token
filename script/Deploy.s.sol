// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {RWAAssetToken} from "../src/RWAAssetToken.sol";

/// @notice Deploys RWAAssetToken behind a UUPS (ERC1967) proxy.
/// @dev Env: PRIVATE_KEY deployer key; ADMIN optional (defaults to deployer).
contract Deploy is Script {
    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address admin = vm.envOr("ADMIN", vm.addr(pk));

        vm.startBroadcast(pk);
        RWAAssetToken impl = new RWAAssetToken();
        bytes memory init = abi.encodeCall(RWAAssetToken.initialize, (admin));
        address proxy = address(new ERC1967Proxy(address(impl), init));
        vm.stopBroadcast();

        console2.log("RWAAssetToken impl: ", address(impl));
        console2.log("RWAAssetToken proxy:", proxy);
        console2.log("admin:              ", admin);
    }
}
