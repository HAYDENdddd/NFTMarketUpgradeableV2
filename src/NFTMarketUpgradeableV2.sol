// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

// 【修改1】导入可升级版本的合约
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts-upgradeable/utils/cryptography/EIP712Upgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "./Interfaces.sol";

// 【V2新功能】可升级的NFT市场合约V2版本 - 添加离线签名上架功能
contract NFTMarketUpgradeableV2 is
    Initializable,
    ITokenReceiver,
    OwnableUpgradeable,
    EIP712Upgradeable,
    UUPSUpgradeable
{
    // 优化后的上架信息结构体
    struct OptimizedListing {
        address seller; // 20 bytes
        uint96 price; // 12 bytes
        // 总共32字节，完美填满一个存储槽
        // active状态通过price > 0来判断，节省存储
    }

    // 白名单管理优化 - 使用打包结构
    struct WhitelistData {
        uint128 count; // 白名单数量 - 16 bytes
        uint128 maxSize; // 最大白名单大小 - 16 bytes
        // 一个存储槽: count(16) + maxSize(16) = 32 bytes
    }

    // 【V2新增】签名上架结构体
    struct SignedListing {
        uint256 tokenId; // NFT token ID
        uint256 price; // 上架价格
        uint256 deadline; // 签名过期时间
        uint256 nonce; // 防重放攻击的随机数
    }

    // EIP-712 类型哈希
    bytes32 private constant PERMIT_BUY_TYPEHASH =
        keccak256("PermitBuy(address buyer,uint256 tokenId,uint256 deadline)");

    // 【V2新增】签名上架的EIP-712类型哈希
    bytes32 private constant SIGNED_LIST_TYPEHASH =
        keccak256(
            "SignedList(address seller,uint256 tokenId,uint256 price,uint256 deadline,uint256 nonce)"
        );

    // 【修改3】更新版本号为V2
    string public constant VERSION = "2.0.0";

    // 状态变量
    WhitelistData public whitelistData; // 白名单元数据
    mapping(address => bool) public whitelist; // 白名单映射
    address[] public whitelistArray; // 白名单数组
    IERC721 public nftContract; // NFT合约
    IERC20 public tokenContract; // Token合约
    mapping(uint256 => OptimizedListing) public listings; // 优化后的上架映射

    // 【V2新增】签名相关状态变量
    mapping(address => uint256) public nonces; // 用户nonce映射，防重放攻击
    mapping(bytes32 => bool) public usedSignatures; // 已使用的签名哈希

    // 事件定义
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

    // 【V2新增】签名上架事件
    event NFTListedWithSignature(
        uint256 indexed tokenId,
        address indexed seller,
        uint256 price,
        uint256 nonce
    );

    // 【修改4】移除构造函数，添加初始化函数
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    // 【修改5】初始化函数替代构造函数
    function initialize(
        address _nftContract,
        address _tokenContract
    ) public initializer {
        __Ownable_init(msg.sender);
        __EIP712_init("NFTMarketUpgradeableV2", "2");
        __UUPSUpgradeable_init();

        nftContract = IMyNFT(_nftContract);
        tokenContract = IERC20(_tokenContract);
        whitelistData = WhitelistData({
            count: 0,
            maxSize: 1000 // 设置最大白名单大小
        });
    }

    // 【修改6】添加升级授权函数
    function _authorizeUpgrade(
        address newImplementation
    ) internal override onlyOwner {}

    // 【修改7】添加版本查询函数
    function getVersion() external pure returns (string memory) {
        return VERSION;
    }

    // 【V2新增】获取用户当前nonce
    function getNonce(address user) external view returns (uint256) {
        return nonces[user];
    }

    // 【V2新增】核心功能：离线签名上架NFT
    function listWithSignature(
        SignedListing calldata listingData,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external {
        require(listingData.deadline >= block.timestamp, "Signature expired");
        require(
            listingData.price > 0 && listingData.price <= type(uint96).max,
            "Invalid price range"
        );

        // 验证nonce
        require(listingData.nonce == nonces[msg.sender], "Invalid nonce");

        // 构造签名哈希
        bytes32 structHash = keccak256(
            abi.encode(
                SIGNED_LIST_TYPEHASH,
                msg.sender,
                listingData.tokenId,
                listingData.price,
                listingData.deadline,
                listingData.nonce
            )
        );
        bytes32 hash = _hashTypedDataV4(structHash);

        // 防止签名重放攻击
        require(!usedSignatures[hash], "Signature already used");
        usedSignatures[hash] = true;

        // 验证签名
        address signer = ECDSA.recover(hash, v, r, s);
        require(signer == msg.sender, "Invalid signature");

        // 验证NFT所有权和授权
        require(
            nftContract.ownerOf(listingData.tokenId) == msg.sender,
            "Not the owner of this NFT"
        );
        require(
            nftContract.isApprovedForAll(msg.sender, address(this)),
            "NFT not approved for marketplace - use setApprovalForAll"
        );

        // 更新nonce
        nonces[msg.sender]++;

        // 上架NFT
        listings[listingData.tokenId] = OptimizedListing({
            seller: msg.sender,
            price: uint96(listingData.price)
        });

        emit NFTListedWithSignature(
            listingData.tokenId,
            msg.sender,
            listingData.price,
            listingData.nonce
        );
        emit NFTListed(listingData.tokenId, msg.sender, listingData.price);
    }

    // 【V2新增】批量签名上架功能
    function batchListWithSignature(
        SignedListing[] calldata listingDataArray,
        uint8[] calldata vArray,
        bytes32[] calldata rArray,
        bytes32[] calldata sArray
    ) external {
        require(
            listingDataArray.length == vArray.length &&
                listingDataArray.length == rArray.length &&
                listingDataArray.length == sArray.length,
            "Array lengths mismatch"
        );
        require(listingDataArray.length <= 10, "Too many listings in batch");

        for (uint256 i = 0; i < listingDataArray.length; i++) {
            SignedListing calldata listingData = listingDataArray[i];

            require(
                listingData.deadline >= block.timestamp,
                "Signature expired"
            );
            require(
                listingData.price > 0 && listingData.price <= type(uint96).max,
                "Invalid price range"
            );
            require(
                listingData.nonce == nonces[msg.sender] + i,
                "Invalid nonce sequence"
            );

            // 构造签名哈希
            bytes32 structHash = keccak256(
                abi.encode(
                    SIGNED_LIST_TYPEHASH,
                    msg.sender,
                    listingData.tokenId,
                    listingData.price,
                    listingData.deadline,
                    listingData.nonce
                )
            );
            bytes32 hash = _hashTypedDataV4(structHash);

            require(!usedSignatures[hash], "Signature already used");
            usedSignatures[hash] = true;

            // 验证签名
            address signer = ECDSA.recover(
                hash,
                vArray[i],
                rArray[i],
                sArray[i]
            );
            require(signer == msg.sender, "Invalid signature");

            // 验证NFT所有权和授权
            require(
                nftContract.ownerOf(listingData.tokenId) == msg.sender,
                "Not the owner of this NFT"
            );
            require(
                nftContract.isApprovedForAll(msg.sender, address(this)),
                "NFT not approved for marketplace"
            );

            // 上架NFT
            listings[listingData.tokenId] = OptimizedListing({
                seller: msg.sender,
                price: uint96(listingData.price)
            });

            emit NFTListedWithSignature(
                listingData.tokenId,
                msg.sender,
                listingData.price,
                listingData.nonce
            );
            emit NFTListed(listingData.tokenId, msg.sender, listingData.price);
        }

        // 批量更新nonce
        nonces[msg.sender] += listingDataArray.length;
    }

    // 保留原有的直接上架功能
    function list(uint256 tokenId, uint256 price) external {
        require(price > 0 && price <= type(uint96).max, "Invalid price range");
        require(
            nftContract.ownerOf(tokenId) == msg.sender,
            "Not the owner of this NFT"
        );
        require(
            nftContract.getApproved(tokenId) == address(this) ||
                nftContract.isApprovedForAll(msg.sender, address(this)),
            "NFT not approved for marketplace"
        );

        listings[tokenId] = OptimizedListing({
            seller: msg.sender,
            price: uint96(price)
        });

        emit NFTListed(tokenId, msg.sender, price);
    }

    // 白名单管理函数（保持不变）
    function addWhitelist(address _whitelist) external onlyOwner {
        require(_whitelist != address(0), "Invalid whitelist address");
        require(!whitelist[_whitelist], "Address already whitelisted");
        require(whitelistData.count < whitelistData.maxSize, "Whitelist full");

        whitelist[_whitelist] = true;
        whitelistArray.push(_whitelist);
        whitelistData.count++;
    }

    function removeWhitelist(address _whitelist) external onlyOwner {
        require(whitelist[_whitelist], "Address not whitelisted");
        whitelist[_whitelist] = false;

        uint256 length = whitelistArray.length;
        for (uint256 i = 0; i < length; i++) {
            if (whitelistArray[i] == _whitelist) {
                whitelistArray[i] = whitelistArray[length - 1];
                whitelistArray.pop();
                break;
            }
        }
        whitelistData.count--;
    }

    function isWhitelisted(address _address) external view returns (bool) {
        return whitelist[_address];
    }

    function getWhitelistAddresses() external view returns (address[] memory) {
        return whitelistArray;
    }

    function getWhitelistCount() external view returns (uint256) {
        return whitelistData.count;
    }

    // 购买函数（保持不变）
    function buyNFT(uint256 tokenId) external {
        OptimizedListing memory listing = listings[tokenId];
        require(listing.price > 0, "NFT not listed for sale");
        require(listing.seller != msg.sender, "Cannot buy your own NFT");

        address seller = listing.seller;
        uint256 price = listing.price;

        delete listings[tokenId];

        require(
            tokenContract.transferFrom(msg.sender, seller, price),
            "Token transfer failed"
        );
        nftContract.safeTransferFrom(seller, msg.sender, tokenId);

        emit NFTSold(tokenId, seller, msg.sender, price);
    }

    // 代币接收函数（保持不变）
    function tokensReceived(
        address from,
        uint256 amount,
        bytes calldata data
    ) external override {
        require(
            msg.sender == address(tokenContract),
            "Only token contract can call"
        );

        uint256 tokenId = abi.decode(data, (uint256));
        OptimizedListing memory listing = listings[tokenId];
        require(listing.price > 0, "NFT not listed for sale");
        require(listing.seller != from, "Cannot buy your own NFT");
        require(amount >= listing.price, "Insufficient token amount");

        address seller = listing.seller;
        uint256 price = listing.price;

        delete listings[tokenId];

        if (amount > price) {
            require(
                tokenContract.transfer(from, amount - price),
                "Refund transfer failed"
            );
        }
        require(
            tokenContract.transfer(seller, price),
            "Payment transfer failed"
        );

        nftContract.safeTransferFrom(seller, from, tokenId);
        emit NFTSold(tokenId, seller, from, price);
    }

    // 签名购买函数（保持不变）
    function permitBuy(
        uint256 tokenId,
        uint256 deadline,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external {
        require(deadline >= block.timestamp, "PERMIT_DEADLINE_EXPIRED");
        require(whitelist[msg.sender], "Buyer not whitelisted");

        bytes32 structHash = keccak256(
            abi.encode(PERMIT_BUY_TYPEHASH, msg.sender, tokenId, deadline)
        );
        bytes32 hash = _hashTypedDataV4(structHash);
        address signer = ECDSA.recover(hash, v, r, s);
        require(signer != address(0), "Invalid signature");
        require(signer == owner(), "Signature must be from contract owner");

        OptimizedListing memory listing = listings[tokenId];
        require(listing.price > 0, "NFT not listed for sale");
        require(listing.seller != msg.sender, "Cannot buy your own NFT");

        address seller = listing.seller;
        uint256 listingPrice = listing.price;

        delete listings[tokenId];

        require(
            tokenContract.transferFrom(msg.sender, seller, listingPrice),
            "Token transfer failed"
        );
        nftContract.safeTransferFrom(seller, msg.sender, tokenId);

        emit NFTSold(tokenId, seller, msg.sender, listingPrice);
    }

    // 查询函数（保持不变）
    function getListing(
        uint256 tokenId
    ) external view returns (address seller, uint256 price, bool active) {
        OptimizedListing memory listing = listings[tokenId];
        return (listing.seller, listing.price, listing.price > 0);
    }

    function getAllListings()
        external
        view
        returns (
            uint256[] memory tokenIds,
            address[] memory sellers,
            uint256[] memory prices
        )
    {
        uint256 maxTokenId = 100;
        uint256[] memory tempTokenIds = new uint256[](maxTokenId);
        address[] memory tempSellers = new address[](maxTokenId);
        uint256[] memory tempPrices = new uint256[](maxTokenId);

        uint256 activeCount = 0;

        for (uint256 i = 1; i <= maxTokenId; i++) {
            OptimizedListing memory listing = listings[i];
            if (listing.price > 0) {
                tempTokenIds[activeCount] = i;
                tempSellers[activeCount] = listing.seller;
                tempPrices[activeCount] = listing.price;
                activeCount++;
            }
        }

        tokenIds = new uint256[](activeCount);
        sellers = new address[](activeCount);
        prices = new uint256[](activeCount);

        for (uint256 i = 0; i < activeCount; i++) {
            tokenIds[i] = tempTokenIds[i];
            sellers[i] = tempSellers[i];
            prices[i] = tempPrices[i];
        }

        return (tokenIds, sellers, prices);
    }

    // 【修改8】V2版本的重新初始化函数
    function reinitialize(
        uint8 version
    ) external reinitializer(version) onlyOwner {
        // V2版本的初始化逻辑
        // 如果从V1升级到V2，这里可以添加新状态变量的初始化
        // 例如：初始化新的映射或设置默认值
    }

    // 【新增】暴露DOMAIN_SEPARATOR函数供测试使用
    function DOMAIN_SEPARATOR() external view returns (bytes32) {
        return _domainSeparatorV4();
    }

    // 【新增】暴露SIGNED_LIST_TYPEHASH常量供测试使用
    function getSignedListTypehash() external pure returns (bytes32) {
        return SIGNED_LIST_TYPEHASH;
    }
}
