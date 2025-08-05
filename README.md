# NFT Market Upgradeable

一个基于OpenZeppelin可升级合约框架的NFT市场智能合约项目，支持从V1到V2的无缝升级。

## 项目特性

- 🔄 **可升级架构**: 使用ERC1967代理模式，支持合约逻辑升级
- 🎨 **NFT交易**: 支持NFT的上架、购买和管理
- 🔐 **EIP-712签名**: V2版本支持链下签名上架功能
- 👥 **白名单管理**: 支持白名单用户管理
- 🧪 **完整测试**: 包含升级前后状态一致性测试

## 合约地址 (Sepolia测试网)

### 核心合约
- **代理合约 (Proxy)**: `0x37e30c47e0de60fa921e65fea1e547e6f4d4cd52`
- **V1实现合约**: `0x244d672380367d50165672a99b19abec804b4a58`
- **V2实现合约**: `0x3f5875ccd642bf084709e7ffb529291d1386f1b8`

### 依赖合约
- **NFT合约**: `0xf013f1a06494d6ce253fecee0b33c576d868ed2e`
- **Token合约**: `0x88cf71fdda47996f4fc66f6ce24bbaec42d13ceb`

### 区块链浏览器链接
- [代理合约](https://sepolia.etherscan.io/address/0x37e30c47e0de60fa921e65fea1e547e6f4d4cd52)
- [V1实现合约](https://sepolia.etherscan.io/address/0x244d672380367d50165672a99b19abec804b4a58)
- [V2实现合约](https://sepolia.etherscan.io/address/0x3f5875ccd642bf084709e7ffb529291d1386f1b8)

## 技术栈

- **Foundry**: 以太坊开发工具链
- **OpenZeppelin**: 可升级合约框架
- **Solidity**: 智能合约开发语言

## 测试结果

项目包含完整的升级测试用例，验证升级前后状态保持一致：

```
Ran 5 tests for test/NFTMarketUpgradeTest.t.sol:NFTMarketUpgradeTest
[PASS] testCompleteUpgradeWorkflow() (gas: 3293720)
[PASS] testUpgradeToV2() (gas: 3166960)
[PASS] testV1BasicFunctionality() (gas: 129723)
[PASS] testV1WhitelistFunctionality() (gas: 200032)
[PASS] testV2NewFeatures() (gas: 3036299)

Suite result: ok. 5 passed; 0 failed; 0 skipped
```

### 测试覆盖范围
- ✅ V1基本功能测试
- ✅ V1白名单功能测试
- ✅ 升级到V2测试（状态保持一致）
- ✅ V2新功能测试（EIP-712签名）
- ✅ 完整升级工作流测试

## 使用说明

### 环境准备

```shell
# 安装依赖
forge install

# 编译合约
forge build
```

### 运行测试

```shell
# 运行所有测试
forge test

# 运行详细测试（包含日志）
forge test -vvv

# 运行特定测试文件
forge test --match-path test/NFTMarketUpgradeTest.t.sol
```

### 部署合约

```shell
# 部署到测试网（需要配置.env文件）
forge script script/DeployMarket.s.sol:DeployMarket --fork-url $SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast --verify
```

### 环境变量配置

创建 `.env` 文件（不要提交到Git）：

```env
SEPOLIA_RPC_URL=your_rpc_url
PRIVATE_KEY=your_private_key
ETHERSCAN_API_KEY=your_etherscan_api_key
```

## 安全注意事项

⚠️ **重要**: 
- 永远不要将私钥提交到版本控制系统
- 使用 `.gitignore` 忽略 `.env` 文件
- 在生产环境中使用硬件钱包或多签钱包
- 定期轮换API密钥

## 项目结构

```
├── src/
│   ├── NFTMarketUpgradeableV1.sol    # V1实现合约
│   ├── NFTMarketUpgradeableV2.sol    # V2实现合约
│   ├── MyNFT.sol                     # NFT合约
│   └── MockHTT.sol                   # 测试Token合约
├── test/
│   └── NFTMarketUpgradeTest.t.sol    # 升级测试用例
├── script/
│   └── DeployMarket.s.sol            # 部署脚本
└── test_logs.txt                     # 测试日志
```

## 许可证

MIT License
