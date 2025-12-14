# Complete Setup Guide

This guide walks you through setting up the entire Police Complaint Management System from scratch.

## Prerequisites

- Node.js v16+ and npm
- Git
- A Supabase account (free tier available)
- Basic understanding of blockchain and smart contracts

## Step 1: Supabase Setup

### 1.1 Create Supabase Project

1. Go to [supabase.com](https://supabase.com)
2. Sign up or log in
3. Create a new project
4. Wait for the project to be provisioned

### 1.2 Create Tables

In your Supabase project, go to SQL Editor and run:

```sql
-- Create police_users table
CREATE TABLE police_users (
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
CREATE TABLE complaint_index (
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

### 1.3 Get Credentials

From your Supabase project settings:

1. Go to Settings → API
2. Copy:
   - Project URL → `SUPABASE_URL`
   - `anon public` key → `SUPABASE_ANON_KEY`
   - `service_role` key → `SUPABASE_SERVICE_ROLE_KEY`

## Step 2: Project Setup

### 2.1 Clone/Download Repository

```bash
cd c:\Users\siddi\Desktop\BlockChain\PoliceComplaintSystem
```

### 2.2 Install Root Dependencies

```bash
npm install
```

### 2.3 Create Environment File

```bash
cp .env.example .env
```

Edit `.env` with your Supabase credentials:

```
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_ANON_KEY=your_anon_key
SUPABASE_SERVICE_ROLE_KEY=your_service_role_key
HARDHAT_PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb476cadccce5b6a3cfdf69c3c628
IPFS_GATEWAY=http://127.0.0.1:8080
LOCAL_STORAGE_PATH=./local_storage
```

## Step 3: Blockchain Setup

### 3.1 Start Hardhat Node

Open a new terminal and run:

```bash
npx hardhat node
```

This starts a local Ethereum node at `http://127.0.0.1:8545`. Keep this running.

**Output will show:**
- 20 test accounts with private keys
- Network running at http://127.0.0.1:8545

### 3.2 Deploy Smart Contract

In a new terminal:

```bash
npx hardhat run --network localhost scripts/deploy.js
```

**Output will show:**
- Contract deployment address
- Automatically saved to `.env` as `CONTRACT_ADDRESS`

### 3.3 Verify Deployment

```bash
npx hardhat console --network localhost
```

In the console:

```javascript
const ComplaintRegistry = await ethers.getContractFactory("ComplaintRegistry");
const contract = ComplaintRegistry.attach("0x5FbDB2315678afccb333f8a9c45b65d30061dFfb");
await contract.getComplaintCount();
// Should return: 0n (BigInt)
```

Type `.exit` to exit console.

## Step 4: Backend Setup

### 4.1 Install Dependencies

```bash
cd backend
npm install
cd ..
```

### 4.2 Create Backend .env

The backend uses the root `.env` file. Ensure these variables are set:

```
SUPABASE_URL=...
SUPABASE_SERVICE_ROLE_KEY=...
HARDHAT_RPC_URL=http://127.0.0.1:8545
CONTRACT_ADDRESS=...
LOCAL_STORAGE_PATH=./local_storage
BACKEND_PORT=3001
```

### 4.3 Start Backend Server

```bash
cd backend
npm run start
```

Backend will start on `http://localhost:3001`

**Test the backend:**

```bash
curl http://localhost:3001/health
# Should return: {"status":"ok","timestamp":"..."}
```

## Step 5: Frontend Setup

### 5.1 Install Dependencies

```bash
cd frontend
npm install
cd ..
```

### 5.2 Create Frontend .env

Create `frontend/.env.local`:

```
VITE_API_URL=http://localhost:3001
VITE_SUPABASE_URL=https://your-project.supabase.co
VITE_SUPABASE_ANON_KEY=your_anon_key
```

### 5.3 Start Frontend

```bash
cd frontend
npm run dev
```

Frontend will start on `http://localhost:5173`

## Step 6: Testing the System

### 6.1 Test Complaint Submission

1. Open `http://localhost:5173`
2. Click "Add Complaint"
3. Fill in the form:
   - Complaint Details: "Test complaint"
   - Complainer Name: "John Doe"
   - Station: "Central Police Station"
   - Upload a test file (optional)
4. Click "Submit Complaint"
5. Should see success message with transaction hash

### 6.2 Verify Blockchain Registration

In Hardhat console:

```javascript
const ComplaintRegistry = await ethers.getContractFactory("ComplaintRegistry");
const contract = ComplaintRegistry.attach("0x5FbDB2315678afccb333f8a9c45b65d30061dFfb");
const count = await contract.getComplaintCount();
console.log("Complaint count:", count.toString());
```

### 6.3 Test Police Login

1. Go to `http://localhost:5173/police-register`
2. Register with:
   - Email: `officer@example.com`
   - Password: `SecurePassword123!`
   - Username: `officer1`
   - Station: `Central Police Station`
3. Should auto-login and redirect to dashboard
4. Dashboard should show submitted complaints

### 6.4 Test Complaint Verification

1. From dashboard, click on a complaint
2. Should see:
   - Full complaint details
   - Verification status (Verified/Mismatch)
   - On-chain hash
   - Local hash
   - Supporting documents

## Step 7: Running Tests

### Smart Contract Tests

```bash
npx hardhat test
```

### Backend Tests

```bash
cd backend
npm test
cd ..
```

## Step 8: Production Deployment

### Frontend Deployment (Netlify)

```bash
cd frontend
npm run build
# Deploy dist/ folder to Netlify
```

### Backend Deployment (Heroku/Railway)

```bash
cd backend
# Configure for production
npm start
```

### Smart Contract Deployment (Mainnet)

For production, deploy to a real network:

```bash
npx hardhat run scripts/deploy.js --network mainnet
```

## Troubleshooting

### Issue: "Cannot find module" errors

**Solution:**
```bash
npm install
cd backend && npm install
cd ../frontend && npm install
```

### Issue: Hardhat node not starting

**Solution:**
```bash
# Kill any existing process on port 8545
netstat -ano | findstr :8545
taskkill /PID <PID> /F

# Try again
npx hardhat node
```

### Issue: Contract deployment fails

**Solution:**
1. Ensure Hardhat node is running
2. Check private key in `.env`
3. Ensure sufficient balance (test accounts have plenty)

### Issue: Supabase connection errors

**Solution:**
1. Verify credentials in `.env`
2. Check Supabase dashboard for table creation
3. Verify RLS policies are correct

### Issue: Frontend can't connect to backend

**Solution:**
1. Ensure backend is running on port 3001
2. Check `VITE_API_URL` in `frontend/.env.local`
3. Check CORS settings in backend

## Quick Start Commands

Once everything is set up, use these commands to start the system:

**Terminal 1 - Blockchain:**
```bash
npx hardhat node
```

**Terminal 2 - Backend:**
```bash
cd backend && npm run start
```

**Terminal 3 - Frontend:**
```bash
cd frontend && npm run dev
```

Then open `http://localhost:5173` in your browser.

## Architecture Overview

```
┌─────────────────────────────────────────────────────┐
│                    Frontend (React)                  │
│              http://localhost:5173                   │
└────────────────────┬────────────────────────────────┘
                     │
                     │ HTTP/REST
                     │
┌────────────────────▼────────────────────────────────┐
│                  Backend (Express)                   │
│              http://localhost:3001                   │
├─────────────────────────────────────────────────────┤
│  ┌──────────────┐  ┌──────────────┐  ┌────────────┐ │
│  │   Supabase   │  │   Hardhat    │  │   Local    │ │
│  │   (Auth &    │  │  (Blockchain)│  │  Storage   │ │
│  │   Indexing)  │  │              │  │  (Files)   │ │
│  └──────────────┘  └──────────────┘  └────────────┘ │
└─────────────────────────────────────────────────────┘
```

## Support

For issues or questions:

1. Check the README.md files in each module
2. Review the SETUP.md (this file)
3. Check error messages in console
4. Verify all environment variables are set correctly

## Next Steps

After successful setup:

1. Explore the codebase
2. Run the test suite
3. Try submitting multiple complaints
4. Test police dashboard filtering
5. Verify blockchain records
6. Deploy to production

Good luck! 🚀
