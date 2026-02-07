// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts-upgradeable/token/ERC721/ERC721Upgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";

contract BizflipFactory is
    Initializable,
    ERC721Upgradeable,
    OwnableUpgradeable,
    ReentrancyGuard,
    UUPSUpgradeable
{
    uint256 private _currentTokenId;
    uint256 public mintFee;
    uint256 private _collectedFees;

    struct PropertyDetails {
        uint256 tokenId;
        string name;
        string ipfsHash;
        uint256 price;
        PropertyType propertyType;
        bool listed;
    }

    struct Offer {
        address buyer;
        uint256 amount;
        string envelopeID;
        bool accepted;
        bool withdrawn;
        OfferType offerType;
    }

    enum PropertyType {
        Sale,
        Investment,
        Both
    }
    enum OfferType {
        Purchase,
        Investment
    }

    mapping(uint256 => PropertyDetails) public propertyDetails;
    mapping(uint256 => Offer[]) public offers;

    event PropertyMinted(
        address indexed owner,
        uint256 indexed tokenId,
        string name
    );
    event PropertyListed(uint256 indexed tokenId, uint256 price);
    event OfferMade(
        uint256 indexed tokenId,
        address indexed buyer,
        uint256 amount,
        OfferType offerType
    );
    event OfferAccepted(uint256 indexed tokenId, uint256 offerIndex);
    event OfferRejected(uint256 indexed tokenId, uint256 offerIndex);
    event OfferWithdrawn(uint256 indexed tokenId, address indexed buyer);
    event SaleFinalized(
        uint256 indexed tokenId,
        address indexed from,
        address indexed to
    );

    error NotOwner();
    error InsufficientPayment();
    error InvalidPrice();
    error InvalidOffer();
    error NotListed();
    error InvalidIndex();
    error AlreadyProcessed();
    error TransferFailed();

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(
        string memory name,
        string memory symbol,
        uint256 initialMintFee
    ) public initializer {
        __ERC721_init(name, symbol);
        __Ownable_init(msg.sender);

        require(initialMintFee > 0, "Invalid fee");
        mintFee = initialMintFee;
    }

    function _authorizeUpgrade(
        address newImplementation
    ) internal override onlyOwner {}

    // List new property
    function listProperty(
        string memory name,
        string memory ipfsHash,
        uint256 price,
        PropertyType _propertyType
    ) external payable nonReentrant returns (uint256) {
        if (msg.value != mintFee) revert InsufficientPayment();
        if (price == 0) revert InvalidPrice();

        _collectedFees += msg.value;

        uint256 newTokenId = ++_currentTokenId;

        _safeMint(msg.sender, newTokenId);
        propertyDetails[newTokenId] = PropertyDetails(
            newTokenId,
            name,
            ipfsHash,
            price,
            _propertyType,
            true
        );

        emit PropertyMinted(msg.sender, newTokenId, name);
        emit PropertyListed(newTokenId, price);

        return newTokenId;
    }

    // Make an offer
    function makeOffer(
        uint256 tokenId,
        string memory envelopeID,
        OfferType _offerType
    ) external payable nonReentrant {
        if (ownerOf(tokenId) == msg.sender) revert NotOwner();
        if (!propertyDetails[tokenId].listed) revert NotListed();
        if (msg.value == 0) revert InvalidOffer();

        offers[tokenId].push(
            Offer(msg.sender, msg.value, envelopeID, false, false, _offerType)
        );

        emit OfferMade(tokenId, msg.sender, msg.value, _offerType);
    }

    // Withdraw offer
    function withdrawOffer(
        uint256 tokenId,
        uint256 offerIndex
    ) external nonReentrant {
        if (offerIndex >= offers[tokenId].length) revert InvalidIndex();
        Offer storage offer = offers[tokenId][offerIndex];

        if (offer.buyer != msg.sender) revert NotOwner();
        if (offer.accepted || offer.withdrawn) revert AlreadyProcessed();

        uint256 amount = offer.amount;
        offer.withdrawn = true;
        offer.buyer = address(0);

        (bool success, ) = payable(msg.sender).call{value: amount}("");
        if (!success) revert TransferFailed();

        emit OfferWithdrawn(tokenId, msg.sender);
    }

    // Reject offer
    function rejectOffer(
        uint256 tokenId,
        uint256 offerIndex
    ) external nonReentrant {
        address seller = ownerOf(tokenId);
        if (seller != msg.sender) revert NotOwner();
        if (offerIndex >= offers[tokenId].length) revert InvalidIndex();

        Offer storage offer = offers[tokenId][offerIndex];
        if (offer.accepted || offer.withdrawn) revert AlreadyProcessed();
        if (offer.buyer == address(0)) revert InvalidOffer();

        address buyer = offer.buyer;
        uint256 refundAmount = offer.amount;

        offer.withdrawn = true;
        offer.buyer = address(0);

        (bool success, ) = payable(buyer).call{value: refundAmount}("");
        if (!success) revert TransferFailed();

        emit OfferRejected(tokenId, offerIndex);
    }

    // Finalize sale
    function finalizeSale(
        uint256 tokenId,
        uint256 offerIndex
    ) external nonReentrant {
        address seller = ownerOf(tokenId);
        if (seller != msg.sender) revert NotOwner();
        if (offerIndex >= offers[tokenId].length) revert InvalidIndex();

        Offer storage acceptedOffer = offers[tokenId][offerIndex];
        if (acceptedOffer.accepted || acceptedOffer.withdrawn)
            revert AlreadyProcessed();
        if (acceptedOffer.buyer == address(0)) revert InvalidOffer();

        address buyer = acceptedOffer.buyer;
        uint256 saleAmount = acceptedOffer.amount;

        acceptedOffer.accepted = true;
        acceptedOffer.withdrawn = true;

        emit OfferAccepted(tokenId, offerIndex);

        Offer[] storage tokenOffers = offers[tokenId];
        for (uint256 i = 0; i < tokenOffers.length; i++) {
            if (
                i != offerIndex &&
                !tokenOffers[i].withdrawn &&
                tokenOffers[i].buyer != address(0)
            ) {
                address refundBuyer = tokenOffers[i].buyer;
                uint256 refundAmount = tokenOffers[i].amount;
                tokenOffers[i].withdrawn = true;
                tokenOffers[i].buyer = address(0);

                (bool refundSuccess, ) = payable(refundBuyer).call{
                    value: refundAmount
                }("");
                require(refundSuccess, "Refund failed");
            }
        }

        if (acceptedOffer.offerType == OfferType.Purchase) {
            _transfer(seller, buyer, tokenId);
        }
        (bool sellerSuccess, ) = payable(seller).call{value: saleAmount}("");
        if (!sellerSuccess) revert TransferFailed();
        propertyDetails[tokenId].listed = false;
        propertyDetails[tokenId].price = 0;
        emit SaleFinalized(tokenId, seller, buyer);
        delete offers[tokenId];
    }

    function tokenURI(
        uint256 tokenId
    ) public view override returns (string memory) {
        require(
            _ownerOf(tokenId) != address(0),
            "URI query for nonexistent token"
        );

        PropertyDetails memory data = propertyDetails[tokenId];

        return string(abi.encodePacked("ipfs://", data.ipfsHash));
    }

    // Withdraw collected fees
    function withdrawFees() external onlyOwner nonReentrant {
        uint256 amount = _collectedFees;
        require(amount > 0, "No fees");

        _collectedFees = 0;

        (bool success, ) = payable(owner()).call{value: amount}("");
        if (!success) revert TransferFailed();
    }

    // View functions
    function getOffers(uint256 tokenId) external view returns (Offer[] memory) {
        return offers[tokenId];
    }

    function getOffersByType(
        uint256 tokenId,
        OfferType _offerType
    ) external view returns (Offer[] memory) {
        Offer[] storage allOffers = offers[tokenId];
        uint256 count = 0;

        for (uint256 i = 0; i < allOffers.length; i++) {
            if (allOffers[i].offerType == _offerType) {
                count++;
            }
        }

        Offer[] memory filteredOffers = new Offer[](count);
        uint256 idx = 0;

        for (uint256 i = 0; i < allOffers.length; i++) {
            if (allOffers[i].offerType == _offerType) {
                filteredOffers[idx++] = allOffers[i];
            }
        }

        return filteredOffers;
    }

    function getAllProperties()
        external
        view
        returns (PropertyDetails[] memory)
    {
        PropertyDetails[] memory allProps = new PropertyDetails[](
            _currentTokenId
        );
        for (uint256 i = 1; i <= _currentTokenId; i++) {
            allProps[i - 1] = propertyDetails[i];
        }
        return allProps;
    }

    function getListedProperties()
        external
        view
        returns (PropertyDetails[] memory)
    {
        uint256 count = 0;
        for (uint256 i = 1; i <= _currentTokenId; i++) {
            if (propertyDetails[i].listed) count++;
        }
        PropertyDetails[] memory listedProps = new PropertyDetails[](count);
        uint256 idx = 0;
        for (uint256 i = 1; i <= _currentTokenId; i++) {
            if (propertyDetails[i].listed) {
                listedProps[idx++] = propertyDetails[i];
            }
        }
        return listedProps;
    }

    function getPropertiesByOwner(
        address owner
    ) external view returns (PropertyDetails[] memory) {
        uint256 count = 0;
        for (uint256 i = 1; i <= _currentTokenId; i++) {
            if (ownerOf(i) == owner) count++;
        }

        PropertyDetails[] memory ownedProps = new PropertyDetails[](count);
        uint256 idx = 0;

        for (uint256 i = 1; i <= _currentTokenId; i++) {
            if (ownerOf(i) == owner) {
                ownedProps[idx++] = propertyDetails[i];
            }
        }

        return ownedProps;
    }

    function currentTokenId() external view returns (uint256) {
        return _currentTokenId;
    }
}
