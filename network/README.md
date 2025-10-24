# Lightning Network

Off-chain payment channels for instant, low-cost transactions with on-chain dispute resolution.

## What It Does

Lightning Network creates payment channels between two parties who can transact instantly off-chain. Funds are locked on-chain once, unlimited transactions happen off-chain, and only the final balance is settled on the blockchain.

## Key Features

- **Instant Payments**: No waiting for block confirmations
- **Low Fees**: Avoid transaction fees for every payment
- **State Channels**: Update balances with increasing nonces
- **Dispute Protection**: 24-hour challenge period prevents cheating
- **Cooperative or Forced Close**: Flexible channel closure options

## How It Works

1. **Open**: Both parties deposit funds into a channel
2. **Transact**: Update balances off-chain with signed states
3. **Close**: Settle final balance on-chain (cooperative or challenged)

## Example

```
Alice & Bob open channel: 10 STX each
Off-chain: Alice → Bob 3 STX (A: 7, B: 13)
Off-chain: Bob → Alice 1 STX (A: 8, B: 12)
Off-chain: Alice → Bob 2 STX (A: 6, B: 14)
Close channel: Final settlement (A: 6, B: 14)

Result: 3 instant payments, only 2 on-chain transactions
```

## Core Functions

**Channel Management:**
- `open-channel` - Lock funds and create channel
- `update-state` - Update off-chain balance with new nonce
- `cooperative-close` - Mutual agreement to close

**Dispute Resolution:**
- `initiate-challenge` - Submit state for contested close
- `respond-to-challenge` - Counter with newer state
- `finalize-challenge` - Execute after 24-hour period

**Fund Recovery:**
- `withdraw` - Claim funds from closed channel

## State Updates

Each state includes:
- Balance for participant A
- Balance for participant B
- Nonce (must increase with each update)

Higher nonce = newer state. During disputes, newest valid state wins.

## Security Model

- **Challenge Period**: 24 hours (~144 blocks) to dispute
- **Nonce Verification**: Only states with higher nonces accepted
- **Balance Validation**: Total always equals initial deposits
- **Emergency Close**: Admin override for critical issues

## Use Cases

- Micropayments (streaming, per-use services)
- Gaming transactions
- Frequent trading pairs
- Subscription payments
- Peer-to-peer payments

## Tech Stack

- **Language**: Clarity
- **Settlement**: On-chain finalization
- **Dispute**: Time-locked challenge mechanism
- **Capacity**: Up to 20 channels per participant

## Benefits

**Speed**: Instant vs ~10 minute block times  
**Cost**: Pennies vs dollars per transaction  
**Privacy**: Off-chain states not publicly broadcast  
**Scalability**: Unlimited throughput per channel