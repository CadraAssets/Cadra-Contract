// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

contract MockAggregatorV3 {
    struct Round {
        int256 answer;
        uint256 updatedAt;
        uint80 answeredInRound;
    }

    uint8 public immutable decimals;
    mapping(uint80 id => Round round) public rounds;

    constructor(uint8 decimals_) {
        decimals = decimals_;
    }

    function setRound(uint80 id, int256 answer, uint256 updatedAt, uint80 answeredInRound) external {
        rounds[id] = Round(answer, updatedAt, answeredInRound);
    }

    function getRoundData(uint80 id) external view returns (uint80, int256, uint256, uint256, uint80) {
        Round memory round = rounds[id];
        return (id, round.answer, round.updatedAt, round.updatedAt, round.answeredInRound);
    }
}
