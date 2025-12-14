# Police Complaint Management System - Client Overview

## Executive Summary

A **blockchain-enabled Police Complaint Management System** that ensures transparency, security, and integrity in complaint handling. Every complaint is cryptographically verified and immutably recorded on a local Ethereum blockchain, while maintaining privacy by storing full data locally.

### Key Benefits
- **Transparency**: All complaints recorded on blockchain with immutable timestamps
- **Security**: Cryptographic hashing ensures data integrity
- **Privacy**: Full complaint data stored locally, only hash on blockchain
- **Auditability**: Complete audit trail of all complaint changes
- **Efficiency**: Fast complaint listing and searching via Supabase index

---

## System Architecture

### Three-Layer Architecture

```
┌─────────────────────────────────────────────────────────┐
│              Frontend (React + Vite)                     │
│         User Interface for Complaint Management          │
│              http://localhost:5173                       │
└──────────────────────┬──────────────────────────────────┘
                       │ REST API (Axios)
┌──────────────────────▼──────────────────────────────────┐
│            Backend (Node.js + Express)                   │
│      Business Logic & Blockchain Integration             │
│              http://localhost:3001                       │
└──────────────────────┬──────────────────────────────────┘
                       │
        ┌──────────────┼──────────────┐
        ▼              ▼              ▼
   ┌─────────┐  ┌──────────┐  ┌────────────┐
   │Supabase │  │ Hardhat  │  │   Local    │
   │ (Cloud) │  │Blockchain│  │  Storage   │
   └─────────┘  └──────────┘  └────────────┘
```

---

## How It Works - Complete Flow

### 1. Complaint Submission Flow

```
User fills complaint form
    ↓
Frontend sends to Backend
    ↓
Backend receives files & complaint data
    ↓
Files stored locally in ./local_storage/
    ↓
Complaint JSON created with all details
    ↓
Complaint JSON stored locally
    ↓
SHA256 hash computed from JSON
    ↓
Hash converted to bytes32 (blockchain format)
    ↓
Smart contract registers hash on blockchain
    ↓
Complaint index created in Supabase
    ↓
Success response with transaction hash
```

**Code Reference - Backend Route:**
```javascript
// File: backend/src/routes/complaints.js (Line 23-117)
router.post("/", upload.array("documents"), async (req, res) => {
  // 1. Extract complaint data from request
  const { complaintDetails, complainerName, ... } = req.body;
  
  // 2. Store files locally
  const documentReferences = req.files.map(file => {
    return storeFileLocally(file.buffer, file.originalname);
  });
  
  // 3. Create complaint object
  const complaintData = {
    complaintId,
    complaintDetails,
    complainer: { name, contact, address },
    suspect: { name, contact, address },
    documents: documentReferences,
    submittedAt: new Date().toISOString(),
    status: "open"
  };
  
  // 4. Store complaint JSON locally
  const complaintStorage = storeComplaintLocally(complaintData, complaintId);
  
  // 5. Compute hash
  const complaintHash = complaintStorage.hash; // 0x827666b0f4e16204...
  const hashBytes32 = ethers.id(complaintHash); // 0x9307f115d753a509...
  
  // 6. Register on blockchain
  const blockchainResult = await registerComplaintOnChain(complaintId, hashBytes32);
  
  // 7. Create Supabase index
  await createComplaintIndex({
    complaintId,
    shortTitle: complaintDetails.substring(0, 100),
    cid: complaintHash,
    status: "open",
    station,
    submitterContact: complainerContact,
    reportType
  });
  
  // 8. Return success
  res.status(201).json({
    success: true,
    complaintId,
    txHash: blockchainResult.txHash,
    hash: complaintHash
  });
});
```

### 2. Police Registration & Login Flow

```
Police officer fills registration form
    ↓
Backend creates user in Supabase Auth
    ↓
Email auto-confirmed (no confirmation needed)
    ↓
Police profile created in Supabase DB
    ↓
Auto-login with JWT token
    ↓
Redirected to Dashboard
```

**Code Reference - Registration:**
```javascript
// File: backend/src/routes/auth.js (Line 23-71)
router.post("/register", async (req, res) => {
  const { email, password, username, contact, address, station } = req.body;
  
  // Use admin client for auto-confirmation
  const adminClient = createAdminClient(
    process.env.SUPABASE_URL,
    process.env.SUPABASE_SERVICE_ROLE_KEY
  );
  
  const { data: authData, error: authError } = await adminClient.auth.admin.createUser({
    email,
    password,
    email_confirm: true // Auto-confirm - no email needed
  });
  
  // Create police profile
  await createPoliceUserProfile({
    id: authData.user.id,
    username,
    email,
    contact,
    address,
    station
  });
  
  res.status(201).json({
    success: true,
    user: { id: authData.user.id, email, username }
  });
});
```

### 3. Complaint Verification Flow

```
Police views complaint detail
    ↓
Backend fetches complaint from local storage
    ↓
Backend fetches blockchain data
    ↓
Backend computes local hash
    ↓
Backend converts to bytes32
    ↓
Backend compares with on-chain hash
    ↓
If match → "✓ Verified"
If mismatch → "✗ Verification Failed"
```

**Code Reference - Verification:**
```javascript
// File: backend/src/routes/verify.js (Line 16-68)
router.get("/:complaintId", async (req, res) => {
  const { complaintId } = req.params;
  
  // 1. Get local complaint
  const localComplaint = retrieveComplaintLocally(complaintId);
  const localHash = computeStoredComplaintHash(complaintId);
  // Result: 0x827666b0f4e16204beda25b6f525dd2741a398a4b5fba0908...
  
  // 2. Get blockchain data
  const blockchainData = await getComplaintFromChain(complaintId);
  // Result: { cidHash: 0x9307f115d753a509..., submitter, timestamp, status }
  
  // 3. Convert local hash to bytes32
  const localHashBytes32 = ethers.id(localHash);
  // Result: 0x9307f115d753a509... (should match on-chain)
  
  // 4. Compare hashes
  const hashesMatch = blockchainData.cidHash.toLowerCase() === 
                      localHashBytes32.toLowerCase();
  
  // 5. Return verification status
  res.json({
    success: true,
    verification: {
      status: hashesMatch ? "verified" : "mismatch",
      isVerified: hashesMatch,
      localHash,
      onChainHash: blockchainData.cidHash,
      hashMatch: hashesMatch
    }
  });
});
```

---

## Blockchain Implementation Details

### Smart Contract - ComplaintRegistry.sol

**Location:** `contracts/ComplaintRegistry.sol`

#### Data Structure
```solidity
// File: contracts/ComplaintRegistry.sol (Line 1-50)
pragma solidity ^0.8.19;

contract ComplaintRegistry {
  // Complaint record structure
  struct Complaint {
    bytes32 cidHash;        // Hash of complaint data
    address submitter;      // Address that registered complaint
    uint256 timestamp;      // Block timestamp
    uint8 status;          // 0=open, 1=closed, 2=revoked
  }
  
  // Mapping: complaintId -> Complaint record
  mapping(string => Complaint) public complaints;
  
  // Array of all complaint IDs
  string[] public complaintIds;
  
  // Events for audit trail
  event ComplaintRegistered(
    string indexed complaintId,
    bytes32 cidHash,
    address indexed submitter
  );
  
  event ComplaintStatusChanged(
    string indexed complaintId,
    uint8 newStatus,
    address indexed changedBy
  );
}
```

#### Key Functions

**1. Register Complaint**
```solidity
// File: contracts/ComplaintRegistry.sol (Line 60-80)
function registerComplaint(string memory complaintId, bytes32 cidHash) 
  public 
  returns (bool) 
{
  // Check if complaint already exists
  require(
    complaints[complaintId].timestamp == 0,
    "Complaint already exists"
  );
  
  // Store complaint on blockchain
  complaints[complaintId] = Complaint({
    cidHash: cidHash,           // Hash of complaint data
    submitter: msg.sender,      // Who submitted
    timestamp: block.timestamp, // When submitted
    status: 0                   // 0 = open
  });
  
  // Add to complaint IDs array
  complaintIds.push(complaintId);
  
  // Emit event for audit trail
  emit ComplaintRegistered(complaintId, cidHash, msg.sender);
  
  return true;
}
```

**Backend calls this:**
```javascript
// File: backend/src/utils/blockchain.js (Line 75-105)
export async function registerComplaintOnChain(complaintId, hashBytes32) {
  if (!contract) {
    throw new Error("Blockchain not initialized");
  }
  
  try {
    // Call smart contract function
    const tx = await contract.registerComplaint(complaintId, hashBytes32);
    
    // Wait for transaction to be mined
    const receipt = await tx.wait();
    
    return {
      txHash: receipt.hash,
      blockNumber: receipt.blockNumber,
      gasUsed: receipt.gasUsed.toString()
    };
  } catch (error) {
    console.error("Error registering complaint:", error.message);
    throw error;
  }
}
```

**2. Get Complaint**
```solidity
// File: contracts/ComplaintRegistry.sol (Line 95-110)
function getComplaint(string memory complaintId) 
  public 
  view 
  returns (bytes32, address, uint256, uint8) 
{
  Complaint memory complaint = complaints[complaintId];
  
  require(
    complaint.timestamp != 0,
    "Complaint does not exist"
  );
  
  return (
    complaint.cidHash,
    complaint.submitter,
    complaint.timestamp,
    complaint.status
  );
}
```

**Backend calls this:**
```javascript
// File: backend/src/utils/blockchain.js (Line 131-149)
export async function getComplaintFromChain(complaintId) {
  if (!contract) {
    throw new Error("Blockchain not initialized");
  }
  
  try {
    // Call smart contract function
    const complaint = await contract.getComplaint(complaintId);
    
    return {
      cidHash: complaint[0],           // bytes32 hash
      submitter: complaint[1],         // address
      timestamp: complaint[2].toString(), // uint256
      status: complaint[3]             // uint8
    };
  } catch (error) {
    console.error("Error fetching complaint from chain:", error.message);
    throw error;
  }
}
```

**3. Update Status**
```solidity
// File: contracts/ComplaintRegistry.sol (Line 112-130)
function updateStatus(string memory complaintId, uint8 newStatus) 
  public 
  onlyOwner 
  returns (bool) 
{
  require(
    complaints[complaintId].timestamp != 0,
    "Complaint does not exist"
  );
  
  require(newStatus <= 2, "Invalid status");
  
  // Update status on blockchain
  complaints[complaintId].status = newStatus;
  
  // Emit event for audit trail
  emit ComplaintStatusChanged(complaintId, newStatus, msg.sender);
  
  return true;
}
```

### Hash Verification Process

**How hashing works:**

```
Step 1: Complaint JSON created
{
  "complaintId": "CPT-1764344823002-820ec6ff",
  "complaintDetails": "Someone broke into my house...",
  "complainer": { "name": "Srinivas Rao", ... },
  "suspect": { "name": "Unknown", ... },
  "documents": [ { "filename": "report.pdf", ... } ],
  "submittedAt": "2025-11-28T09:17:03.000Z",
  "status": "open"
}

Step 2: Convert to JSON string with formatting
jsonString = JSON.stringify(complaintData, null, 2)

Step 3: Compute SHA256 hash
SHA256(jsonString) = 827666b0f4e16204beda25b6f525dd2741a398a4b5fba0908...

Step 4: Add 0x prefix
localHash = "0x827666b0f4e16204beda25b6f525dd2741a398a4b5fba0908..."

Step 5: Convert to bytes32 using ethers.id()
hashBytes32 = ethers.id(localHash) = "0x9307f115d753a509..."

Step 6: Store on blockchain
complaints[complaintId].cidHash = 0x9307f115d753a509...

Step 7: Later, verify by recomputing
localHash = computeStoredComplaintHash(complaintId)
localHashBytes32 = ethers.id(localHash)
onChainHash = blockchain.getComplaint(complaintId).cidHash

if (localHashBytes32 === onChainHash) {
  console.log("✓ Verified - Data is authentic");
} else {
  console.log("✗ Mismatch - Data was modified");
}
```

**Code Reference:**
```javascript
// File: backend/src/utils/storage.js (Line 138-143)
export function computeStoredComplaintHash(complaintId) {
  const complaint = retrieveComplaintLocally(complaintId);
  // Use same formatting as when stored (with 2-space indentation)
  const jsonString = JSON.stringify(complaint, null, 2);
  const hash = crypto.createHash("sha256").update(jsonString).digest("hex");
  return "0x" + hash;
}

// File: backend/src/routes/verify.js (Line 30-42)
const localHashBytes32 = ethers.id(localHash);
const hashesMatch = blockchainData.cidHash.toLowerCase() === 
                    localHashBytes32.toLowerCase();

if (hashesMatch) {
  verificationStatus = "verified";
} else {
  verificationStatus = "mismatch";
}
```

---

## Data Storage Strategy

### What's Stored Where?

| Data | Location | Why |
|------|----------|-----|
| Full complaint details | Local Storage | Privacy - not on public blockchain |
| Uploaded documents | Local Storage | Privacy - not on public blockchain |
| Complaint hash | Blockchain | Immutable proof of authenticity |
| Submitter address | Blockchain | Audit trail |
| Timestamp | Blockchain | Immutable record of when submitted |
| Status | Blockchain | Immutable status history |
| Quick search index | Supabase DB | Fast listing and filtering |
| Police profiles | Supabase DB | User management |

### Local Storage Structure
```
local_storage/
├── CPT-1764344823002-820ec6ff.json    (Complaint JSON)
├── 1764344823002_report.pdf            (Uploaded document)
├── 1764344823002_photo.jpg             (Uploaded document)
└── ...
```

**Code Reference:**
```javascript
// File: backend/src/utils/storage.js (Line 69-89)
export function storeComplaintLocally(complaintData, complaintId) {
  ensureStorageDir();
  
  // Convert to JSON with formatting
  const jsonString = JSON.stringify(complaintData, null, 2);
  const fileId = `${complaintId}.json`;
  const filePath = path.join(LOCAL_STORAGE_PATH, fileId);
  
  // Write JSON file
  fs.writeFileSync(filePath, jsonString);
  
  // Compute hash
  const contentHash = crypto.createHash("sha256")
    .update(jsonString)
    .digest("hex");
  
  return {
    fileId,
    path: filePath,
    hash: "0x" + contentHash,
    size: jsonString.length,
    storedAt: new Date().toISOString()
  };
}
```

---

## Setup & Installation

### Prerequisites
- Node.js v16 or higher
- npm or yarn
- Supabase account (free tier available)
- 4 terminal windows

### Step 1: Clone & Setup

```bash
cd c:\Users\siddi\Desktop\BlockChain\PoliceComplaintSystem
cp .env.example .env
```

### Step 2: Configure Supabase

Edit `.env` file:
```
SUPABASE_URL=https://fwdgzycwksuwncpmvbtw.supabase.co
SUPABASE_ANON_KEY=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
SUPABASE_SERVICE_ROLE_KEY=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
```

### Step 3: Create Supabase Tables

Go to Supabase Dashboard → SQL Editor → Run:

```sql
-- Create police_users table
CREATE TABLE IF NOT EXISTS police_users (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  username TEXT UNIQUE NOT NULL,
  email TEXT UNIQUE NOT NULL,
  contact TEXT,
  address TEXT,
  station TEXT,
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW()
);

-- Create complaint_index table
CREATE TABLE IF NOT EXISTS complaint_index (
  id SERIAL PRIMARY KEY,
  complaint_id TEXT UNIQUE NOT NULL,
  short_title TEXT,
  cid TEXT,
  status TEXT DEFAULT 'open',
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW(),
  station TEXT,
  submitter_contact TEXT,
  report_type TEXT
);

-- Enable RLS
ALTER TABLE police_users ENABLE ROW LEVEL SECURITY;
ALTER TABLE complaint_index ENABLE ROW LEVEL SECURITY;

-- Create policies
CREATE POLICY "Users can read their own profile" ON police_users
  FOR SELECT USING (auth.uid() = id);

CREATE POLICY "Police can read complaint index" ON complaint_index
  FOR SELECT USING (true);
```

### Step 4: Install Dependencies

```bash
# Root
npm install

# Backend
cd backend
npm install

# Frontend
cd ../frontend
npm install
```

### Step 5: Start Services

**Terminal 1 - Blockchain:**
```bash
npx hardhat node
```
Wait for: "Started HTTP and WebSocket JSON-RPC server"

**Terminal 2 - Deploy Contract:**
```bash
npx hardhat run --network localhost scripts/deploy.js
```
Wait for: "Contract address saved to .env"

**Terminal 3 - Backend:**
```bash
cd backend
npm run start
```
Wait for: "✓ Backend server running on http://localhost:3001"

**Terminal 4 - Frontend:**
```bash
cd frontend
npm run dev
```
Wait for: "Local: http://localhost:5173/"

### Step 6: Access Application

Open: **http://localhost:5173**

---

## Key Commands

### Blockchain
```bash
# Start local blockchain node
npx hardhat node

# Deploy contract
npx hardhat run --network localhost scripts/deploy.js

# Run contract tests
npx hardhat test

# Check contract deployment
npx hardhat verify --network localhost <CONTRACT_ADDRESS>
```

### Backend
```bash
# Install dependencies
npm install

# Start server
npm run start

# Run tests
npm test

# Check health
curl http://localhost:3001/health
```

### Frontend
```bash
# Install dependencies
npm install

# Start dev server
npm run dev

# Build for production
npm run build

# Preview production build
npm run preview
```

---

## API Endpoints

### Public Endpoints

**Submit Complaint**
```
POST /api/complaints
Content-Type: multipart/form-data

Body:
- complaintDetails (string)
- complainerName (string)
- complainerContact (string)
- complainerAddress (string)
- suspectName (string, optional)
- suspectContact (string, optional)
- suspectAddress (string, optional)
- reportType (string)
- station (string)
- documents (files, optional)

Response:
{
  "success": true,
  "complaintId": "CPT-1764344823002-820ec6ff",
  "txHash": "0x7a6b7f535589dad650b3a79135d81b087ffe910e6aa8454c4e6f75d904ee472f",
  "hash": "0x827666b0f4e16204beda25b6f525dd2741a398a4b5fba0908..."
}
```

**List Complaints**
```
GET /api/complaints?station=Jubilee%20Hills&status=open

Response:
{
  "success": true,
  "complaints": [
    {
      "complaint_id": "CPT-1764344823002-820ec6ff",
      "short_title": "Someone broke into my house...",
      "station": "Jubilee Hills Police Station",
      "report_type": "theft",
      "status": "open",
      "created_at": "2025-11-28T09:17:03.000Z"
    }
  ]
}
```

**Get Complaint Details**
```
GET /api/complaints/:complaintId

Response:
{
  "success": true,
  "complaint": { ... full complaint data ... },
  "blockchain": {
    "cidHash": "0x9307f115d753a509...",
    "submitter": "0x70997970C51812dc3A010C7d01b50e0d17dc79C8",
    "timestamp": "1764344823",
    "status": "0"
  },
  "index": { ... supabase data ... }
}
```

**Verify Complaint**
```
GET /api/verify/:complaintId

Response:
{
  "success": true,
  "verification": {
    "status": "verified",
    "isVerified": true,
    "localHash": "0x827666b0f4e16204...",
    "onChainHash": "0x9307f115d753a509...",
    "hashMatch": true
  }
}
```

### Protected Endpoints (Require JWT Token)

**Police Register**
```
POST /api/auth/register
Content-Type: application/json

Body:
{
  "email": "officer@police.com",
  "password": "SecurePassword123!",
  "username": "officer1",
  "contact": "9876543210",
  "address": "Police Station",
  "station": "Jubilee Hills Police Station"
}

Response:
{
  "success": true,
  "user": {
    "id": "uuid",
    "email": "officer@police.com",
    "username": "officer1"
  }
}
```

**Police Login**
```
POST /api/auth/login
Content-Type: application/json

Body:
{
  "email": "officer@police.com",
  "password": "SecurePassword123!"
}

Response:
{
  "success": true,
  "session": {
    "accessToken": "eyJhbGciOiJIUzI1NiIs...",
    "user": { ... user data ... }
  }
}
```

**Update Complaint Status**
```
POST /api/complaints/:complaintId/status
Authorization: Bearer <JWT_TOKEN>
Content-Type: application/json

Body:
{
  "status": "closed"
}

Response:
{
  "success": true,
  "txHash": "0x...",
  "message": "Status updated successfully"
}
```

---

## Security Features

### 1. Data Integrity
- **SHA256 Hashing**: Every complaint is hashed
- **Blockchain Verification**: Hash stored immutably on blockchain
- **Tamper Detection**: Any modification detected via hash mismatch

### 2. Authentication
- **Supabase Auth**: Industry-standard authentication
- **JWT Tokens**: Secure token-based API access
- **Auto-confirmation**: No email verification needed for police

### 3. Privacy
- **Local Storage**: Full complaint data never leaves server
- **Hash-only Blockchain**: Only hash stored on-chain, not full data
- **No PII on Blockchain**: Personal information stays private

### 4. Access Control
- **Role-based**: Police can only see complaints
- **RLS Policies**: Supabase row-level security
- **Owner-only**: Only contract owner can update status

---

## Blockchain Technology Explained

### Why Blockchain?

1. **Immutability**: Once recorded, complaint cannot be modified
2. **Transparency**: All changes logged with timestamps
3. **Auditability**: Complete history of all actions
4. **Trust**: No central authority needed - cryptography ensures authenticity

### How It Works

```
Complaint Submitted
    ↓
Data hashed using SHA256
    ↓
Hash stored on blockchain
    ↓
Blockchain records:
  - Hash (proof of data)
  - Submitter address (who submitted)
  - Timestamp (when submitted)
  - Status (current state)
    ↓
Later, anyone can verify:
  - Recompute hash from local data
  - Compare with blockchain hash
  - If match → Data is authentic
  - If mismatch → Data was modified
```

### Smart Contract Functions

```solidity
// Register complaint with hash
registerComplaint(complaintId, cidHash)

// Get complaint data from blockchain
getComplaint(complaintId)

// Update complaint status
updateStatus(complaintId, newStatus)

// Verify complaint hash
verifyComplaint(complaintId, cidHash)
```

### Events (Audit Trail)

Every action emits an event:

```solidity
event ComplaintRegistered(
  string indexed complaintId,
  bytes32 cidHash,
  address indexed submitter
);

event ComplaintStatusChanged(
  string indexed complaintId,
  uint8 newStatus,
  address indexed changedBy
);
```

These events are logged on blockchain and can be queried anytime.

---

## Troubleshooting

### Issue: "Sender doesn't have enough funds"
**Solution**: Hardhat node was restarted. Redeploy contract:
```bash
npx hardhat run --network localhost scripts/deploy.js
```

### Issue: "Complaint does not exist"
**Solution**: Contract was redeployed. Old complaints won't work. Submit new complaint.

### Issue: "Email not confirmed"
**Solution**: Backend now auto-confirms emails. Restart backend:
```bash
cd backend && npm run start
```

### Issue: "Verification Failed - Mismatch"
**Solution**: This is normal if data was modified. Hash mismatch proves tampering.

### Issue: "Cannot connect to backend"
**Solution**: Ensure backend is running:
```bash
curl http://localhost:3001/health
```

---

## Performance & Scalability

### Current Setup
- Single Hardhat node (local)
- Single Express server
- Single Supabase project
- Local filesystem storage

### For Production
1. **Blockchain**: Deploy to testnet (Goerli) or mainnet (Ethereum)
2. **Backend**: Deploy to cloud (Heroku, Railway, AWS)
3. **Storage**: Use IPFS or cloud storage (S3)
4. **Database**: Supabase handles scaling automatically
5. **Frontend**: Deploy to CDN (Netlify, Vercel)

---

## Support & Documentation

- **README.md**: Full technical documentation
- **SETUP.md**: Detailed setup guide
- **ARCHITECTURE.md**: System architecture details
- **API.md**: Complete API reference
- **DEPLOYMENT.md**: Production deployment guide

---

## Summary

This Police Complaint Management System combines:
- **Modern Web Stack**: React, Node.js, Express
- **Blockchain Security**: Ethereum smart contracts
- **Cloud Database**: Supabase for fast queries
- **Local Storage**: Privacy-first data handling
- **Cryptographic Verification**: SHA256 hashing

Result: A transparent, secure, auditable complaint management system that maintains privacy while ensuring data integrity.
