# Hishabio - Smart Wallet & Expense Tracker

Hishabio is a comprehensive personal finance and smart wallet mobile application built with Flutter. It helps users manage their income, expenses, budgets, and financial analytics with an intuitive and clean user interface.

## 🚀 Features

- **Expense & Income Tracking**: Easily record, categorize, and manage daily transactions.
- **Visual Analytics**: Interactive charts and graphs powered by `fl_chart` to analyze spending habits over time.
- **Local Storage**: Fast and secure offline-first data persistence using Hive and SharedPreferences.
- **State Management**: Robust and reactive state management powered by Flutter Riverpod.
- **Customizable UI**: Styled with Google Fonts, custom SVGs, and modern components for an optimal user experience.
- **Multi-platform Support**: Runs smoothly on Android, iOS, Windows, macOS, Linux, and Web.

## 🛠️ Tech Stack

- **Framework**: [Flutter](https://flutter.dev) (SDK ^3.10.7)
- **State Management**: [Flutter Riverpod](https://pub.dev/packages/flutter_riverpod)
- **Local Database**: [Hive](https://pub.dev/packages/hive) / [Hive Flutter](https://pub.dev/packages/hive_flutter)
- **Charts**: [FL Chart](https://pub.dev/packages/fl_chart)
- **Localization & Formatting**: [Intl](https://pub.dev/packages/intl)
- **Typography & Icons**: [Google Fonts](https://pub.dev/packages/google_fonts), FontAwesome, Cupertino Icons

## 📂 Project Structure

```
hishabio/
├── android/          # Android native configuration
├── ios/              # iOS native configuration
├── lib/              # Main Flutter source code
├── assets/           # Images, fonts, and SVGs
├── test/             # Unit and widget tests
└── pubspec.yaml      # Dependencies and assets configuration
```

## ⚙️ Getting Started

### Prerequisites

Make sure you have Flutter installed on your machine. You can verify your setup with:
```bash
flutter doctor
```

### Installation

1. **Clone the repository:**
   ```bash
   git clone https://github.com/your-username/hishabio.git
   cd hishabio
   ```

2. **Install dependencies:**
   ```bash
   flutter pub get
   ```

3. **Run the app:**
   ```bash
   flutter run
   ```

## 📄 License

This project is private and confidential.
