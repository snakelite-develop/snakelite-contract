
pragma solidity ^0.8.20;

import {Skill3Base} from "./skill-base.sol";

contract Skill3Core is Skill3Base {

    error InsufficientPool();

    constructor(address _bet, address _stake, address _operator, address _treasury) Skill3Base(_bet, _stake, _operator, _treasury){
    }

    function _initOdds(Market storage m) internal override {
        m.pool.oddsLong = 2 * BASIS_POINTS_UNIT;
        m.pool.oddsShort = 2 * BASIS_POINTS_UNIT;
    }

    function _initLiquidity(Market storage m) internal override {
        m.pool.baseLong = marketInitialAmount;
        m.pool.baseShort = marketInitialAmount;
        m.pool.totalLong = marketInitialAmount;
        m.pool.totalShort = marketInitialAmount;
    }

    function _lockMarketLogic(string memory , Market storage m, uint256 ) internal override {
        uint256 total = m.pool.totalLong + m.pool.totalShort;

        m.pool.oddsLong = m.pool.totalLong > 0 ? total * BASIS_POINTS_UNIT / m.pool.totalLong : 0;
        m.pool.oddsShort = m.pool.totalShort > 0 ? total * BASIS_POINTS_UNIT / m.pool.totalShort : 0;

        if (poolAmount < m.pool.baseLong + m.pool.baseShort) revert PoolTooSmall();

        poolAmount -= m.pool.baseLong + m.pool.baseShort;
    }

    function _closeMarketLogic(string memory , Market storage m, uint256 ) internal override {

        uint256 losingPool = (m.statusData.result == MarketResult.Long) ? m.pool.totalShort : m.pool.totalLong;

        m.reward.distributableReward = (losingPool * (BASIS_POINTS_UNIT - _totalFeeRatio())) / BASIS_POINTS_UNIT;

        m.reward.protocolReward = (losingPool * protocolRatio) / BASIS_POINTS_UNIT;
        m.reward.oracleReward = (losingPool * oracleRatio) / BASIS_POINTS_UNIT;
        m.reward.stakedReward = (losingPool * stakedRewardRatio) / BASIS_POINTS_UNIT;

        m.reward.poolReward = losingPool
            - m.reward.distributableReward
            - m.reward.protocolReward
            - m.reward.oracleReward
            - m.reward.stakedReward;

        poolAmount += m.reward.poolReward;
        protocolBalance += m.reward.protocolReward;
        oracleBalance += m.reward.oracleReward;

        if (totalStakedAmount > 0) {

            stakedRewardBalance += m.reward.stakedReward;
        } else {

            protocolBalance += m.reward.stakedReward;
        }
    }

    function _calculateWinReward(string memory betId, Market storage m) internal override {

        Bet storage b = userBets[betId];
        if (m.reward.distributableReward > m.reward.settledReward) {
            uint256 winningTotal = (m.statusData.result == MarketResult.Long) ? m.pool.totalLong : m.pool.totalShort;
            uint256 shareAmount = (b.netAmount * m.reward.distributableReward) / winningTotal;
            if (m.reward.settledReward + shareAmount > m.reward.distributableReward) {
                shareAmount = m.reward.distributableReward - m.reward.settledReward;
            }
            m.reward.settledReward += shareAmount;
            b.reward = b.netAmount + shareAmount;
        } else {
            b.reward = b.netAmount;
        }
    }

    function _handleWinningBase(string memory , Market storage m, MarketResult result) internal override {
        if (result == MarketResult.Long) {
            poolAmount += m.pool.baseLong;
        } else if (result == MarketResult.Short) {
            poolAmount += m.pool.baseShort;
        }
    }

    function _calcMakeBetRisk(string memory , Market storage , BetDir , uint256 ) internal view override {

    }

    function _calcCreateMarketRisk() internal view override {
        uint256 totalLiquidity = marketInitialAmount * 2 + balanceThreshold;

        uint256 maxAllowed = (poolAmount * maxInitialAmountRatio) / BASIS_POINTS_UNIT;

        if (totalLiquidity * (openMarketCount + 1) > maxAllowed) revert PoolTooSmall();

        if (poolAmount < totalLiquidity) revert InsufficientPool();
    }

    function _estimateSimulatedOdds(string memory marketId) internal view override
    returns (uint256 oddsLong, uint256 oddsShort)
    {
        Market storage m = markets[marketId];

        uint256 simTotalLong = m.pool.totalLong;
        uint256 simTotalShort = m.pool.totalShort;

        uint256 simTotal = simTotalLong + simTotalShort;

        oddsLong = simTotalLong > 0 ? simTotal * BASIS_POINTS_UNIT / simTotalLong : 0;
        oddsShort = simTotalShort > 0 ? simTotal * BASIS_POINTS_UNIT / simTotalShort : 0;
    }
}
