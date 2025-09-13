# 🔄 Subscription Management Contract

> Automate recurring subscription payments without central intermediaries on the Stacks blockchain ⚡

## 📋 Overview

This smart contract enables decentralized subscription management, allowing service providers to create subscription plans and users to subscribe with automatic recurring payments. No intermediaries, no centralized control - just pure blockchain automation.

## ✨ Features

- 🎯 **Create Subscription Plans**: Service providers can create custom subscription plans
- 💳 **Automatic Payments**: Recurring payments processed on-chain
- 🔄 **Auto-Renew**: Optional automatic subscription renewal
- ❌ **Cancel Anytime**: Users can cancel subscriptions at any time
- 💰 **Earnings Tracking**: Track total earnings per plan
- 🛡️ **Decentralized**: No central authority required

## 🚀 Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet with STX tokens

### Installation

```bash
git clone <repository-url>
cd Subscription-Management-Contract
clarinet console
```

## 📚 Usage

### For Service Providers

#### 1. Create a Subscription Plan 🎨
```clarity
(contract-call? .Subscription-Management-Contract create-subscription-plan 
  "Premium Service" 
  u1000000  ; 1 STX in microSTX
  u144      ; 144 blocks (~24 hours)
)
```

#### 2. Check Plan Earnings 💰
```clarity
(contract-call? .Subscription-Management-Contract get-plan-earnings 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM 
  u1
)
```

#### 3. Deactivate a Plan 🛑
```clarity
(contract-call? .Subscription-Management-Contract deactivate-plan u1)
```

### For Subscribers

#### 1. Subscribe to a Plan 📝
```clarity
(contract-call? .Subscription-Management-Contract subscribe-to-plan 
  u1    ; plan-id
  true  ; auto-renew enabled
)
```

#### 2. Process Manual Payment 💳
```clarity
(contract-call? .Subscription-Management-Contract process-payment 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM  ; subscriber
  u1                                             ; plan-id
)
```

#### 3. Cancel Subscription ❌
```clarity
(contract-call? .Subscription-Management-Contract cancel-subscription u1)
```

#### 4. Toggle Auto-Renew 🔄
```clarity
(contract-call? .Subscription-Management-Contract toggle-auto-renew u1)
```

### Read-Only Functions

#### Check Subscription Status 📊
```clarity
(contract-call? .Subscription-Management-Contract get-subscription-status 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM 
  u1
)
```

#### Get Plan Details 📋
```clarity
(contract-call? .Subscription-Management-Contract get-subscription-plan u1)
```

#### Check if Subscription is Active ✅
```clarity
(contract-call? .Subscription-Management-Contract is-subscription-active 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM 
  u1
)
```

## 🏗️ Contract Structure

### Data Maps
- **subscription-plans**: Store plan details (price, duration, provider)
- **user-subscriptions**: Track user subscription status and payment schedules
- **plan-earnings**: Monitor total earnings per plan

### Key Functions
- `create-subscription-plan`: Create new subscription plans
- `subscribe-to-plan`: Subscribe to existing plans
- `process-payment`: Handle recurring payments
- `cancel-subscription`: Cancel active subscriptions
- `toggle-auto-renew`: Enable/disable automatic renewal

## 🧪 Testing

```bash
clarinet test
```

## 💡 Example Use Cases

- 🎵 Music streaming services
- 📰 News subscription platforms  
- 🛠️ SaaS tool subscriptions
- 🎮 Gaming platform memberships
- 📚 Educational content access

## ⚠️ Important Notes

- Payments are processed in STX (microSTX)
- Block duration determines payment intervals
- Users must have sufficient STX balance for payments
- Cancelled subscriptions cannot be reactivated (create new subscription)

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Commit your changes
4. Push to the branch
5. Create a Pull Request

## 📄 License

This project is open source and available under the MIT License.

---

Built with ❤️ on Stacks blockchain
