// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Script.sol";
import "forge-std/console.sol";
import "../src/NFTMarketUpgradeableV1.sol";
import "../src/NFTMarketUpgradeableV2.sol";
import "../src/MyNFT.sol";
import "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

// 模拟HTT代币合约
contract MockHTT is ERC20 {
    constructor() ERC20("HT Token", "HTT") {
        _mint(msg.sender, 1000000 * 10 ** 18);
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract DeployMarket is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        console.log(unicode"=== 开始部署NFT市场合约 ===");
        console.log(unicode"部署者地址:", deployer);

        vm.startBroadcast(deployerPrivateKey);

        // 1. 部署NFT合约
        console.log(unicode"\n1. 部署NFT合约");
        MyNFT nft = new MyNFT();
        console.log(unicode"NFT合约地址:", address(nft));

        // 2. 部署代币合约
        console.log(unicode"\n2. 部署代币合约");
        MockHTT token = new MockHTT();
        console.log(unicode"Token合约地址:", address(token));

        // 3. 部署V1实现合约
        console.log(unicode"\n3. 部署V1实现合约");
        NFTMarketUpgradeableV1 implementationV1 = new NFTMarketUpgradeableV1();
        console.log(unicode"V1实现合约地址:", address(implementationV1));

        // 4. 编码初始化数据
        bytes memory initData = abi.encodeWithSelector(
            NFTMarketUpgradeableV1.initialize.selector,
            address(nft),
            address(token)
        );

        // 5. 部署代理合约
        console.log(unicode"\n4. 部署代理合约");
        ERC1967Proxy proxy = new ERC1967Proxy(
            address(implementationV1),
            initData
        );
        console.log(unicode"代理合约地址:", address(proxy));

        // 6. 验证V1部署
        NFTMarketUpgradeableV1 marketV1 = NFTMarketUpgradeableV1(
            address(proxy)
        );
        console.log(unicode"\n5. 验证V1部署");
        console.log(unicode"合约版本:", marketV1.getVersion());
        console.log(unicode"NFT合约地址:", address(marketV1.nftContract()));
        console.log(unicode"Token合约地址:", address(marketV1.tokenContract()));
        console.log(unicode"合约所有者:", marketV1.owner());

        // 7. 部署V2实现合约
        console.log(unicode"\n6. 部署V2实现合约");
        NFTMarketUpgradeableV2 implementationV2 = new NFTMarketUpgradeableV2();
        console.log(unicode"V2实现合约地址:", address(implementationV2));

        // 8. 执行升级到V2
        console.log(unicode"\n7. 执行升级到V2");
        marketV1.upgradeToAndCall(address(implementationV2), "");

        // 9. 验证V2升级
        NFTMarketUpgradeableV2 marketV2 = NFTMarketUpgradeableV2(
            address(proxy)
        );
        console.log(unicode"\n8. 验证V2升级");
        console.log(unicode"升级后版本:", marketV2.getVersion());
        console.log(unicode"NFT合约地址:", address(marketV2.nftContract()));
        console.log(unicode"Token合约地址:", address(marketV2.tokenContract()));
        console.log(unicode"合约所有者:", marketV2.owner());

        vm.stopBroadcast();

        console.log(unicode"\n=== 部署完成 ===");
        console.log(unicode"代理合约地址:", address(proxy));
        console.log(unicode"V1实现合约:", address(implementationV1));
        console.log(unicode"V2实现合约:", address(implementationV2));
        console.log(unicode"NFT合约:", address(nft));
        console.log(unicode"Token合约:", address(token));
    }
}
