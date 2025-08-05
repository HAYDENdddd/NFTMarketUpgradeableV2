// 部署可升级ERC721合约的示例脚本
// 需要安装: npm install @openzeppelin/hardhat-upgrades

const { ethers, upgrades } = require("hardhat");

async function main() {
  console.log("部署可升级的MyNFT合约...");

  // 获取合约工厂
  const MyNFT = await ethers.getContractFactory("MyNFT");

  // 部署代理合约
  const myNFT = await upgrades.deployProxy(MyNFT, [], {
    initializer: "initialize",
    kind: "uups",
  });

  await myNFT.waitForDeployment();

  const proxyAddress = await myNFT.getAddress();
  console.log("MyNFT代理合约地址:", proxyAddress);

  // 获取实现合约地址
  const implementationAddress = await upgrades.erc1967.getImplementationAddress(
    proxyAddress
  );
  console.log("MyNFT实现合约地址:", implementationAddress);

  // 验证合约版本
  const version = await myNFT.getVersion();
  console.log("合约版本:", version);

  // 测试mint功能
  const [owner] = await ethers.getSigners();
  const tx = await myNFT.mint(owner.address, "https://example.com/token/1");
  await tx.wait();

  console.log("成功mint了第一个NFT");
  console.log("当前tokenId计数器:", await myNFT.getCurrentTokenId());
}

// 升级合约的示例函数
async function upgradeContract(proxyAddress) {
  console.log("升级MyNFT合约...");

  // 假设我们有一个新版本的合约MyNFTV2
  const MyNFTV2 = await ethers.getContractFactory("MyNFTV2");

  // 升级合约
  const upgraded = await upgrades.upgradeProxy(proxyAddress, MyNFTV2);

  console.log("合约升级完成");
  console.log("代理地址保持不变:", await upgraded.getAddress());

  // 获取新的实现合约地址
  const newImplementationAddress =
    await upgrades.erc1967.getImplementationAddress(proxyAddress);
  console.log("新的实现合约地址:", newImplementationAddress);
}

if (require.main === module) {
  main()
    .then(() => process.exit(0))
    .catch((error) => {
      console.error(error);
      process.exit(1);
    });
}

module.exports = { main, upgradeContract };
