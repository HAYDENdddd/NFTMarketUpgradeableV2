// 部署和升级NFT市场合约的脚本
// 演示从V1版本升级到V2版本的完整流程

const { ethers, upgrades } = require("hardhat");

async function deployV1() {
  console.log("=== 部署NFT市场合约V1版本 ===");

  // 假设NFT合约和Token合约已经部署
  const nftContractAddress = "0x1234567890123456789012345678901234567890"; // 替换为实际地址
  const tokenContractAddress = "0x0987654321098765432109876543210987654321"; // 替换为实际地址

  // 获取V1合约工厂
  const NFTMarketV1 = await ethers.getContractFactory("NFTMarketUpgradeableV1");

  // 部署V1代理合约
  const marketV1 = await upgrades.deployProxy(
    NFTMarketV1,
    [nftContractAddress, tokenContractAddress],
    {
      initializer: "initialize",
      kind: "uups",
    }
  );

  await marketV1.waitForDeployment();

  const proxyAddress = await marketV1.getAddress();
  console.log("NFT市场代理合约地址:", proxyAddress);

  // 获取实现合约地址
  const implementationV1Address =
    await upgrades.erc1967.getImplementationAddress(proxyAddress);
  console.log("V1实现合约地址:", implementationV1Address);

  // 验证合约版本
  const version = await marketV1.getVersion();
  console.log("合约版本:", version);

  return { marketV1, proxyAddress };
}

async function upgradeToV2(proxyAddress) {
  console.log("\n=== 升级到V2版本 ===");

  // 获取V2合约工厂
  const NFTMarketV2 = await ethers.getContractFactory("NFTMarketUpgradeableV2");

  // 升级合约到V2
  const marketV2 = await upgrades.upgradeProxy(proxyAddress, NFTMarketV2);

  console.log("合约升级完成");
  console.log("代理地址保持不变:", await marketV2.getAddress());

  // 获取新的实现合约地址
  const implementationV2Address =
    await upgrades.erc1967.getImplementationAddress(proxyAddress);
  console.log("V2实现合约地址:", implementationV2Address);

  // 验证新版本
  const newVersion = await marketV2.getVersion();
  console.log("升级后版本:", newVersion);

  return marketV2;
}

async function testV2Features(marketV2) {
  console.log("\n=== 测试V2新功能 ===");

  const [owner, seller, buyer] = await ethers.getSigners();

  // 测试获取nonce
  const nonce = await marketV2.getNonce(seller.address);
  console.log("卖家当前nonce:", nonce.toString());

  // 构造签名上架数据
  const tokenId = 1;
  const price = ethers.parseEther("1.0");
  const deadline = Math.floor(Date.now() / 1000) + 3600; // 1小时后过期

  // 构造EIP-712签名
  const domain = {
    name: "NFTMarketUpgradeableV2",
    version: "2",
    chainId: 31337, // hardhat本地网络
    verifyingContract: await marketV2.getAddress(),
  };

  const types = {
    SignedList: [
      { name: "seller", type: "address" },
      { name: "tokenId", type: "uint256" },
      { name: "price", type: "uint256" },
      { name: "deadline", type: "uint256" },
      { name: "nonce", type: "uint256" },
    ],
  };

  const value = {
    seller: seller.address,
    tokenId: tokenId,
    price: price,
    deadline: deadline,
    nonce: nonce,
  };

  // 生成签名
  const signature = await seller.signTypedData(domain, types, value);
  const { v, r, s } = ethers.Signature.from(signature);

  console.log("签名生成完成");
  console.log("签名数据:", {
    tokenId,
    price: price.toString(),
    deadline,
    nonce: nonce.toString(),
    signature,
  });

  // 注意：实际使用时需要先部署NFT合约并mint NFT给seller
  // 然后seller需要调用setApprovalForAll授权给市场合约

  console.log("\n=== V2功能测试完成 ===");
  console.log("新功能包括:");
  console.log("1. 离线签名上架NFT");
  console.log("2. 批量签名上架");
  console.log("3. Nonce防重放攻击");
  console.log("4. 签名过期时间控制");
}

async function demonstrateUpgradeProcess() {
  console.log("=== NFT市场合约升级演示 ===");

  try {
    // 1. 部署V1版本
    const { marketV1, proxyAddress } = await deployV1();

    // 2. 升级到V2版本
    const marketV2 = await upgradeToV2(proxyAddress);

    // 3. 测试V2新功能
    await testV2Features(marketV2);

    console.log("\n=== 升级演示完成 ===");
  } catch (error) {
    console.error("升级过程中出现错误:", error);
  }
}

// 单独的部署函数
async function deployOnly() {
  const { marketV1, proxyAddress } = await deployV1();
  return { marketV1, proxyAddress };
}

// 单独的升级函数
async function upgradeOnly(proxyAddress) {
  const marketV2 = await upgradeToV2(proxyAddress);
  return marketV2;
}

if (require.main === module) {
  demonstrateUpgradeProcess()
    .then(() => process.exit(0))
    .catch((error) => {
      console.error(error);
      process.exit(1);
    });
}

module.exports = {
  deployV1,
  upgradeToV2,
  testV2Features,
  demonstrateUpgradeProcess,
  deployOnly,
  upgradeOnly,
};
