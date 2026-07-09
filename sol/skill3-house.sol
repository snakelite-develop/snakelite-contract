
pragma solidity ^0.8.20;

import {Skill3Base} from "./skill-base.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

contract Skill3House is Skill3Base {

    error StakeNotAllowed();

    constructor(address _bet, address _stake, address _operator, address _treasury) Skill3Base(_bet, _stake, _operator, _treasury){
        stakedRewardRatio = 0;
        oracleRatio = 0;
        poolRatio = 0;
        protocolRatio = 100;
    }

    uint256 public odd = 18 * BASIS_POINTS_UNIT / 10;

    function setOdd(uint256 _odd) external onlyOwner {
        if (_odd >= 20 * BASIS_POINTS_UNIT / 10) {
            revert RatioTooHigh();
        }
        uint256 old = odd;
        if (old != _odd) {
            odd = _odd;
            emit ParamsUpdated("odd", old, odd);
        }
    }

    function requestStake(uint256 ) external override pure {
        revert StakeNotAllowed();
    }

    function _initOdds(Market storage m) internal override {
        m.pool.oddsLong = odd;
        m.pool.oddsShort = odd;
    }

    function _initLiquidity(Market storage m) internal override {
        m.pool.baseLong = 0;
        m.pool.baseShort = 0;
        m.pool.totalLong = 0;
        m.pool.totalShort = 0;
    }

    function _lockMarketLogic(string memory , Market storage m, uint256 ) internal override {

    }

    function _closeMarketLogic(string memory , Market storage m, uint256 ) internal override {
        uint256 totalNet = m.pool.totalShort + m.pool.totalLong;

        m.reward.protocolReward = ((totalNet) * protocolRatio) / BASIS_POINTS_UNIT;
        protocolBalance += m.reward.protocolReward;

        m.reward.poolReward = totalNet - m.reward.protocolReward;
        poolAmount += m.reward.poolReward;
    }

    function _calculateWinReward(string memory betId, Market storage m) internal override {
        Bet storage b = userBets[betId];
        uint256 reward = b.amount * odd / BASIS_POINTS_UNIT;
        if (poolAmount < reward) revert PoolTooSmall();

        b.reward = reward;
        m.reward.settledReward += reward;

        poolAmount -= reward;
    }

    function _handleWinningBase(string memory , Market storage , MarketResult ) internal override {

    }

    function _calcMakeBetRisk(string memory , Market storage m, BetDir dir, uint256 amount) internal view override {
        uint256 maxAllowed = (poolAmount * maxInitialAmountRatio) / BASIS_POINTS_UNIT;
        uint256 dirAmount = (dir == BetDir.Long ? m.pool.totalLong + amount : m.pool.totalShort + amount);
        uint256 statAmount = (dir == BetDir.Long ? m.pool.totalShort : m.pool.totalLong);
        uint256 diffAmount = (dirAmount >= statAmount ? (dirAmount - statAmount) : (statAmount - dirAmount));

        if (diffAmount * (openMarketCount + 1) > maxAllowed) revert PoolTooSmall();
    }

    function _calcCreateMarketRisk() internal view override {

    }

    function _estimateSimulatedOdds(string memory ) internal view override
    returns (uint256 oddsLong, uint256 oddsShort)
    {
        oddsLong = odd;
        oddsShort = odd;
    }
}
