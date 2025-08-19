# 💳 Subscription Membership with Auto-Renewal

A comprehensive Clarity smart contract implementing a subscription-based membership system with automatic renewal capabilities on the Stacks blockchain.

## 🌟 Features

- 📋 **Three Subscription Tiers**: Basic, Premium, and VIP memberships
- ⏰ **Time-Locked Access**: Members gain access to features only while subscriptions are active
- 🔄 **Auto-Renewal System**: Users can enable automatic subscription renewals
- 💰 **Revenue Tracking**: Comprehensive analytics for subscription earnings
- 🛡️ **Access Control**: Feature-based access management system
- 👑 **Admin Controls**: Contract owner can manage plans and withdraw funds

## 📊 Subscription Plans

| Plan | Duration | Price (STX) | Features |
|------|----------|-------------|----------|
| **Basic** 🥉 | 30 days | 1 STX | Basic content, Email support, Mobile app |
| **Premium** 🥈 | 90 days | 2.5 STX | All basic + Priority support, Analytics, API access |
| **VIP** 🥇 | 365 days | 5 STX | All premium + 24/7 support, Custom integrations, Beta features |

## 🚀 Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity and Stacks blockchain

### Installation

1. Clone this repository:
```bash
git clone <repository-url>
cd Subscription-Membership-with-Auto-Renewal
```

2. Initialize the contract plans:
```bash
clarinet console
>>> (contract-call? .subscription-membership-with-auto-renewal initialize-plans)
```

## 📖 Usage Guide

### For Users

#### 🔐 Subscribe to a Plan
```clarity
;; Subscribe to Basic plan with auto-renewal enabled
(contract-call? .subscription-membership-with-auto-renewal subscribe u1 true)

;; Subscribe to Premium plan without auto-renewal
(contract-call? .subscription-membership-with-auto-renewal subscribe u2 false)

;; Subscribe to VIP plan with auto-renewal
(contract-call? .subscription-membership-with-auto-renewal subscribe u3 true)
```

#### 🔄 Renew Subscription
```clarity
;; Manually renew your subscription
(contract-call? .subscription-membership-with-auto-renewal renew-subscription)
```

#### ❌ Cancel Subscription
```clarity
;; Cancel auto-renewal (subscription remains active until expiry)
(contract-call? .subscription-membership-with-auto-renewal cancel-subscription)
```

#### ⚙️ Update Auto-Renewal Settings
```clarity
;; Enable auto-renewal
(contract-call? .subscription-membership-with-auto-renewal update-auto-renew true)

;; Disable auto-renewal
(contract-call? .subscription-membership-with-auto-renewal update-auto-renew false)
```

### For Queries

#### 📋 Check Subscription Status
```clarity
;; Check if a user is currently subscribed
(contract-call? .subscription-membership-with-auto-renewal is-subscribed 'ST1HTBVD3JG9C05J7HBJTHGR0GGW7KXW28M5JS8QE)

;; Get detailed subscription information
(contract-call? .subscription-membership-with-auto-renewal get-subscription-status 'ST1HTBVD3JG9C05J7HBJTHGR0GGW7KXW28M5JS8QE)
```

#### 🎯 Check Feature Access
```clarity
;; Check if user has access to specific features
(contract-call? .subscription-membership-with-auto-renewal check-access 'ST1HTBVD3JG9C05J7HBJTHGR0GGW7KXW28M5JS8QE "API access")
```

#### 📈 View Plans and Stats
```clarity
;; Get all available subscription plans
(contract-call? .subscription-membership-with-auto-renewal get-all-plans)

;; Get revenue statistics for a specific plan
(contract-call? .subscription-membership-with-auto-renewal get-revenue-stats u1)

;; Get overall contract statistics
(contract-call? .subscription-membership-with-auto-renewal get-contract-stats)
```

### For Administrators

#### 💸 Withdraw Contract Funds
```clarity
;; Withdraw 1 STX from contract balance (owner only)
(contract-call? .subscription-membership-with-auto-renewal withdraw-funds u1000000)
```

#### 🔧 Toggle Auto-Renewal System
```clarity
;; Enable/disable the auto-renewal system globally
(contract-call? .subscription-membership-with-auto-renewal toggle-auto-renewal-system true)
```

## 🔍 Testing

Run the test suite:
```bash
clarinet test
```

## 🏗️ Architecture

### Core Components

- **Subscription Plans**: Predefined membership tiers with pricing and features
- **User Subscriptions**: Individual user membership data with expiration tracking
- **Revenue Tracking**: Analytics for subscription performance
- **Access Control**: Feature-based permission system
- **Auto-Renewal Logic**: Time-based renewal validation

### Security Features

- ✅ Owner-only administrative functions
- ✅ Input validation for all parameters
- ✅ Subscription expiry checks
- ✅ Balance verification before transactions
- ✅ Proper error handling with descriptive codes

## 🛠️ Development

### Project Structure
```
contracts/
├── subscription-membership-with-auto-renewal.clar
tests/
├── subscription-membership-with-auto-renewal_test.ts
```

### Error Codes
- `u100`: Not authorized
- `u101`: Invalid plan
- `u102`: Insufficient funds
- `u103`: Already subscribed
- `u104`: Not subscribed
- `u105`: Subscription expired
- `u106`: Invalid amount
- `u107`: Plan not found

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

## 🎯 Use Cases

- 🎬 **Content Platforms**: Streaming services, educational platforms
- 📱 **SaaS Applications**: Software subscriptions with tiered access
- 🎮 **Gaming Platforms**: Premium memberships with exclusive features
- 📰 **Media Subscriptions**: News sites, magazines with paywall features

---

*Built with ❤️ using Clarity and Stacks blockchain*
