// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Test.sol";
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

contract NFTMarketUpgradeTest is Test {
    NFTMarketUpgradeableV1 public marketV1;
    NFTMarketUpgradeableV2 public marketV2;
    MyNFT public nft;
    MockHTT public token;
    ERC1967Proxy public proxy;

    address public owner = address(this);
    address public seller = address(0x1);
    address public buyer = address(0x2);
    address public user3 = address(0x3);

    uint256 public constant INITIAL_BALANCE = 10000 * 10 ** 18;
    uint256 public constant NFT_PRICE = 100 * 10 ** 18;

    event NFTListed(
        uint256 indexed tokenId,
        address indexed seller,
        uint256 price
    );
    event NFTSold(
        uint256 indexed tokenId,
        address indexed seller,
        address buyer,
        uint256 price
    );
    event WhitelistAdded(address indexed account);

    function setUp() public {
        console.log(unicode"=== 设置测试环境 ===");

        // 部署NFT合约
        nft = new MyNFT();
        console.log(unicode"NFT合约地址:", address(nft));

        // 部署代币合约
        token = new MockHTT();
        console.log(unicode"Token合约地址:", address(token));

        // 部署V1实现合约
        NFTMarketUpgradeableV1 implementationV1 = new NFTMarketUpgradeableV1();
        console.log(unicode"V1实现合约地址:", address(implementationV1));

        // 编码初始化数据
        bytes memory initData = abi.encodeWithSelector(
            NFTMarketUpgradeableV1.initialize.selector,
            address(nft),
            address(token)
        );

        // 部署代理合约
        proxy = new ERC1967Proxy(address(implementationV1), initData);
        marketV1 = NFTMarketUpgradeableV1(address(proxy));
        console.log(unicode"代理合约地址:", address(proxy));

        // 验证初始化
        assertEq(address(marketV1.nftContract()), address(nft));
        assertEq(address(marketV1.tokenContract()), address(token));
        assertEq(marketV1.owner(), owner);
        console.log(unicode"V1版本:", marketV1.getVersion());

        // 设置测试账户余额
        token.mint(seller, INITIAL_BALANCE);
        token.mint(buyer, INITIAL_BALANCE);
        token.mint(user3, INITIAL_BALANCE);

        // 为测试账户铸造NFT
        vm.startPrank(seller);
        nft.mint(seller, "https://example.com/1");
        nft.mint(seller, "https://example.com/2");
        nft.mint(seller, "https://example.com/3");
        nft.setApprovalForAll(address(marketV1), true);
        vm.stopPrank();

        console.log(unicode"测试环境设置完成");
        console.log(unicode"Seller NFT余额:", nft.balanceOf(seller));
        console.log(unicode"Buyer Token余额:", token.balanceOf(buyer));
    }

    function testV1BasicFunctionality() public {
        console.log(unicode"\n=== 测试V1基本功能 ===");

        // 测试上架NFT
        vm.startPrank(seller);
        vm.expectEmit(true, true, false, true);
        emit NFTListed(1, seller, NFT_PRICE);
        marketV1.list(1, NFT_PRICE);
        vm.stopPrank();

        // 验证上架信息
        (address listingSeller, uint256 listingPrice, bool active) = marketV1
            .getListing(1);
        assertEq(listingSeller, seller);
        assertEq(listingPrice, NFT_PRICE);
        assertTrue(active);
        console.log(unicode"NFT 1 上架成功, 价格:", listingPrice);

        // 测试购买NFT
        vm.startPrank(buyer);
        token.approve(address(marketV1), NFT_PRICE);

        uint256 sellerBalanceBefore = token.balanceOf(seller);
        uint256 buyerBalanceBefore = token.balanceOf(buyer);

        vm.expectEmit(true, true, false, true);
        emit NFTSold(1, seller, buyer, NFT_PRICE);
        marketV1.buyNFT(1);
        vm.stopPrank();

        // 验证购买结果
        assertEq(nft.ownerOf(1), buyer);
        assertEq(token.balanceOf(seller), sellerBalanceBefore + NFT_PRICE);
        assertEq(token.balanceOf(buyer), buyerBalanceBefore - NFT_PRICE);

        // 验证上架信息已清除
        (, , bool activeAfter) = marketV1.getListing(1);
        assertFalse(activeAfter);

        console.log(unicode"NFT购买测试通过");
    }

    function testV1WhitelistFunctionality() public {
        console.log(unicode"\n=== 测试V1白名单功能 ===");

        // 添加白名单
        vm.expectEmit(true, false, false, true);
        emit WhitelistAdded(buyer);
        marketV1.addWhitelist(buyer);

        assertTrue(marketV1.isWhitelisted(buyer));
        assertEq(marketV1.getWhitelistCount(), 1);

        // 批量添加白名单
        address[] memory users = new address[](2);
        users[0] = user3;
        users[1] = address(0x4);
        marketV1.addWhitelistBatch(users);

        assertEq(marketV1.getWhitelistCount(), 3);
        assertTrue(marketV1.isWhitelisted(user3));

        console.log(unicode"白名单功能测试通过");
    }

    function testUpgradeToV2() public {
        console.log(unicode"\n=== 测试升级到V2 ===");

        // 确保有足够的NFT
        vm.startPrank(seller);
        uint256 tokenId2 = nft.mint(seller, "https://example.com/test2");
        uint256 tokenId3 = nft.mint(seller, "https://example.com/test3");

        // 记录升级前的状态
        marketV1.list(tokenId2, NFT_PRICE);
        marketV1.list(tokenId3, NFT_PRICE * 2);
        vm.stopPrank();

        marketV1.addWhitelist(buyer);
        marketV1.addWhitelist(user3);

        // 记录升级前的关键状态
        (
            address seller2Before,
            uint256 price2Before,
            bool active2Before
        ) = marketV1.getListing(tokenId2);
        (
            address seller3Before,
            uint256 price3Before,
            bool active3Before
        ) = marketV1.getListing(tokenId3);
        uint256 whitelistCountBefore = marketV1.getWhitelistCount();
        bool buyerWhitelistedBefore = marketV1.isWhitelisted(buyer);
        address ownerBefore = marketV1.owner();

        console.log(unicode"升级前状态:");
        console.log(unicode"- NFT 2 上架价格:", price2Before);
        console.log(unicode"- NFT 3 上架价格:", price3Before);
        console.log(unicode"- 白名单数量:", whitelistCountBefore);
        console.log(unicode"- 合约所有者:", ownerBefore);

        // 部署V2实现合约
        NFTMarketUpgradeableV2 implementationV2 = new NFTMarketUpgradeableV2();
        console.log(unicode"V2实现合约地址:", address(implementationV2));

        // 执行升级
        marketV1.upgradeToAndCall(address(implementationV2), "");

        // 将代理转换为V2接口
        marketV2 = NFTMarketUpgradeableV2(address(proxy));

        console.log(unicode"升级完成, 新版本:", marketV2.getVersion());

        // 验证升级后状态保持一致
        (
            address seller2After,
            uint256 price2After,
            bool active2After
        ) = marketV2.getListing(tokenId2);
        (
            address seller3After,
            uint256 price3After,
            bool active3After
        ) = marketV2.getListing(tokenId3);
        uint256 whitelistCountAfter = marketV2.getWhitelistCount();
        bool buyerWhitelistedAfter = marketV2.isWhitelisted(buyer);
        address ownerAfter = marketV2.owner();

        console.log(unicode"升级后状态:");
        console.log(unicode"- NFT 2 上架价格:", price2After);
        console.log(unicode"- NFT 3 上架价格:", price3After);
        console.log(unicode"- 白名单数量:", whitelistCountAfter);
        console.log(unicode"- 合约所有者:", ownerAfter);

        // 断言状态一致性
        assertEq(
            seller2After,
            seller2Before,
            unicode"NFT 2 卖家地址应保持一致"
        );
        assertEq(price2After, price2Before, unicode"NFT 2 价格应保持一致");
        assertEq(
            active2After,
            active2Before,
            unicode"NFT 2 激活状态应保持一致"
        );

        assertEq(
            seller3After,
            seller3Before,
            unicode"NFT 3 卖家地址应保持一致"
        );
        assertEq(price3After, price3Before, unicode"NFT 3 价格应保持一致");
        assertEq(
            active3After,
            active3Before,
            unicode"NFT 3 激活状态应保持一致"
        );

        assertEq(
            whitelistCountAfter,
            whitelistCountBefore,
            unicode"白名单数量应保持一致"
        );
        assertEq(
            buyerWhitelistedAfter,
            buyerWhitelistedBefore,
            unicode"买家白名单状态应保持一致"
        );
        assertEq(ownerAfter, ownerBefore, unicode"合约所有者应保持一致");

        console.log(unicode"✅ 升级后状态验证通过");
    }

    function testV2NewFeatures() public {
        console.log(unicode"\n=== 测试V2新功能 ===");

        // 先升级到V2
        NFTMarketUpgradeableV2 implementationV2 = new NFTMarketUpgradeableV2();
        marketV1.upgradeToAndCall(address(implementationV2), "");
        marketV2 = NFTMarketUpgradeableV2(address(proxy));

        console.log(unicode"升级到V2完成, 版本:", marketV2.getVersion());

        // 使用私钥生成seller地址
        uint256 sellerPrivateKey = 0x1;
        address testSeller = vm.addr(sellerPrivateKey);

        // 测试获取nonce
        uint256 nonce = marketV2.getNonce(testSeller);
        console.log(unicode"Seller当前nonce:", nonce);
        assertEq(nonce, 0);

        // 先铸造NFT给testSeller
        vm.prank(owner);
        uint256 actualTokenId = nft.mint(testSeller, "https://example.com/2");

        // 准备签名数据
        uint256 price = NFT_PRICE;
        uint256 deadline = block.timestamp + 1 hours;

        // 构造EIP-712签名 - 注意：合约中使用msg.sender，所以这里应该使用调用者地址
        bytes32 domainSeparator = marketV2.DOMAIN_SEPARATOR();
        bytes32 structHash = keccak256(
            abi.encode(
                marketV2.getSignedListTypehash(),
                testSeller, // 这里使用testSeller，因为testSeller会调用这个函数
                actualTokenId,
                price,
                deadline,
                nonce
            )
        );
        bytes32 digest = keccak256(
            abi.encodePacked("\x19\x01", domainSeparator, structHash)
        );

        // 使用seller私钥签名
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(sellerPrivateKey, digest);

        console.log(unicode"签名生成完成");

        // 测试签名上架 - testSeller自己调用
        vm.startPrank(testSeller);
        // 先授权给市场合约
        nft.setApprovalForAll(address(marketV2), true);

        NFTMarketUpgradeableV2.SignedListing
            memory listingData = NFTMarketUpgradeableV2.SignedListing({
                tokenId: actualTokenId,
                price: price,
                deadline: deadline,
                nonce: nonce
            });

        marketV2.listWithSignature(listingData, v, r, s);
        vm.stopPrank();

        // 验证上架结果
        (address listingSeller, uint256 listingPrice, bool active) = marketV2
            .getListing(actualTokenId);
        assertEq(listingSeller, testSeller);
        assertEq(listingPrice, price);
        assertTrue(active);

        // 验证nonce已更新
        uint256 newNonce = marketV2.getNonce(testSeller);
        assertEq(newNonce, nonce + 1);

        console.log(unicode"✅ V2签名上架功能测试通过");
    }

    function testCompleteUpgradeWorkflow() public {
        console.log(unicode"\n=== 完整升级工作流测试 ===");

        // 1. V1阶段 - 建立初始状态
        console.log(unicode"1. 在V1中建立初始状态");
        vm.startPrank(seller);
        marketV1.list(1, NFT_PRICE);
        marketV1.list(2, NFT_PRICE * 2);
        vm.stopPrank();

        marketV1.addWhitelist(buyer);
        marketV1.addWhitelist(user3);

        // 在V1中完成一笔交易
        vm.startPrank(buyer);
        token.approve(address(marketV1), NFT_PRICE);
        marketV1.buyNFT(1);
        vm.stopPrank();

        console.log(unicode"V1阶段完成 - NFT 1已售出, NFT 2仍在售");

        // 2. 升级到V2
        console.log(unicode"2. 执行升级");
        NFTMarketUpgradeableV2 implementationV2 = new NFTMarketUpgradeableV2();
        marketV1.upgradeToAndCall(address(implementationV2), "");
        marketV2 = NFTMarketUpgradeableV2(address(proxy));

        // 3. 验证升级后的状态
        console.log(unicode"3. 验证升级后状态");
        assertEq(nft.ownerOf(1), buyer, unicode"NFT 1应该属于buyer");

        (address seller2, uint256 price2) = marketV2.listings(2);
        bool active2 = price2 > 0;
        assertEq(seller2, seller, unicode"NFT 2卖家应保持不变");
        assertEq(price2, NFT_PRICE * 2, unicode"NFT 2价格应保持不变");
        assertTrue(active2, unicode"NFT 2应该仍在售");

        assertTrue(
            marketV2.isWhitelisted(buyer),
            unicode"buyer应该仍在白名单中"
        );
        assertTrue(
            marketV2.isWhitelisted(user3),
            unicode"user3应该仍在白名单中"
        );

        // 4. 在V2中使用新功能
        console.log(unicode"4. 测试V2新功能");

        // 使用私钥生成testSeller地址
        uint256 sellerPrivateKey = 0x1;
        address testSeller = vm.addr(sellerPrivateKey);

        vm.startPrank(owner);
        uint256 actualTokenId4 = nft.mint(testSeller, "https://example.com/4");
        vm.stopPrank();

        // 使用签名上架新NFT
        uint256 price = NFT_PRICE * 3;
        uint256 deadline = block.timestamp + 1 hours;
        uint256 nonce = marketV2.getNonce(testSeller);

        bytes32 domainSeparator = marketV2.DOMAIN_SEPARATOR();
        bytes32 structHash = keccak256(
            abi.encode(
                marketV2.getSignedListTypehash(),
                testSeller,
                actualTokenId4,
                price,
                deadline,
                nonce
            )
        );
        bytes32 digest = keccak256(
            abi.encodePacked("\x19\x01", domainSeparator, structHash)
        );

        (uint8 v, bytes32 r, bytes32 s) = vm.sign(sellerPrivateKey, digest);

        vm.startPrank(testSeller);
        // 先授权给市场合约
        nft.setApprovalForAll(address(marketV2), true);

        NFTMarketUpgradeableV2.SignedListing
            memory listingData4 = NFTMarketUpgradeableV2.SignedListing({
                tokenId: actualTokenId4,
                price: price,
                deadline: deadline,
                nonce: nonce
            });
        marketV2.listWithSignature(listingData4, v, r, s);
        vm.stopPrank();

        // 验证新功能工作正常
        (address seller4, uint256 price4, bool active4) = marketV2.getListing(
            actualTokenId4
        );
        assertEq(seller4, testSeller);
        assertEq(price4, price);
        assertTrue(active4);

        console.log(unicode"✅ 完整升级工作流测试通过");
        console.log(unicode"- V1功能正常工作");
        console.log(unicode"- 升级过程无数据丢失");
        console.log(unicode"- V2新功能正常工作");
        console.log(unicode"- 所有状态保持一致");
    }
}
