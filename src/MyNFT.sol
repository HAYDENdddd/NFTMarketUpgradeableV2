// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

// 【修改1】导入可升级版本的合约 - 使用Upgradeable版本替代普通版本
import "@openzeppelin/contracts-upgradeable/token/ERC721/ERC721Upgradeable.sol";
import "@openzeppelin/contracts-upgradeable/token/ERC721/extensions/ERC721URIStorageUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts/utils/Strings.sol";

// 【修改2】继承可升级版本的基类，添加UUPSUpgradeable支持UUPS升级模式
contract MyNFT is
    Initializable,
    ERC721Upgradeable,
    ERC721URIStorageUpgradeable,
    OwnableUpgradeable,
    UUPSUpgradeable
{
    uint256 private _tokenIdCounter;

    // 【修改3】添加版本号用于跟踪合约版本
    string public constant VERSION = "1.0.0";

    // 【修改4】移除构造函数，添加初始化函数 - 可升级合约不能使用构造函数
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    // 【修改5】初始化函数替代构造函数 - 只能被调用一次
    function initialize() public initializer {
        __ERC721_init("MyNFT", "MNFT");
        __ERC721URIStorage_init();
        __Ownable_init(msg.sender);
        __UUPSUpgradeable_init();
        _tokenIdCounter = 1;
    }

    function mint(address to, string memory uri) external returns (uint256) {
        uint256 tokenId = _tokenIdCounter;
        _tokenIdCounter++;
        _mint(to, tokenId);
        _setTokenURI(tokenId, uri);
        return tokenId;
    }

    function safeMint(
        address to,
        string memory uri
    ) external returns (uint256) {
        uint256 tokenId = _tokenIdCounter;
        _tokenIdCounter++;
        _safeMint(to, tokenId);
        _setTokenURI(tokenId, uri);
        return tokenId;
    }

    // Owner-only mint function for admin purposes
    function adminMint(
        address to,
        string memory uri
    ) external onlyOwner returns (uint256) {
        uint256 tokenId = _tokenIdCounter;
        _tokenIdCounter++;
        _mint(to, tokenId);
        _setTokenURI(tokenId, uri);
        return tokenId;
    }

    function getCurrentTokenId() external view returns (uint256) {
        return _tokenIdCounter;
    }

    function tokenURI(
        uint256 tokenId
    )
        public
        view
        virtual
        override(ERC721Upgradeable, ERC721URIStorageUpgradeable)
        returns (string memory)
    {
        return super.tokenURI(tokenId);
    }

    function supportsInterface(
        bytes4 interfaceId
    )
        public
        view
        virtual
        override(ERC721Upgradeable, ERC721URIStorageUpgradeable)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }

    // 【修改6】添加升级授权函数 - 只有owner可以升级合约
    function _authorizeUpgrade(
        address newImplementation
    ) internal override onlyOwner {}

    // 【修改7】添加获取版本信息的函数
    function getVersion() external pure returns (string memory) {
        return VERSION;
    }

    // 【修改8】添加升级后的初始化函数，用于未来版本升级时的数据迁移
    function reinitialize(
        uint8 version
    ) external reinitializer(version) onlyOwner {
        // 在这里可以添加升级后需要执行的逻辑
        // 例如：新增状态变量的初始化等
    }
}
