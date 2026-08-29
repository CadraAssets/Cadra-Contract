// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

contract MockVerifierProxy {
    bytes public response;

    function setResponse(bytes calldata response_) external {
        response = response_;
    }

    function verify(bytes calldata, bytes calldata) external view returns (bytes memory) {
        return response;
    }
}
