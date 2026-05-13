# SSMCS - Small Shop Management & Compliance System

SSMCS is a comprehensive management and compliance system designed specifically for small businesses. It provides a robust suite of tools to manage inventory, track sales, handle credit, and ensure regulatory compliance, all accessible through a multi-platform Flutter application backed by a powerful FastAPI microservices architecture.

## 🚀 Features

*   **Multi-platform Support:** Run on Android, iOS, Web, and Desktop (Windows, macOS, Linux).
*   **Inventory Management:** Track stock levels, manage products, and use barcode scanning for quick updates.
*   **Sales & Analytics:** Real-time sales tracking with insightful charts and data visualization.
*   **Credit Management:** Manage customer credit, repayments, and detailed history.
*   **Microservices Architecture:** Specialized APIs for Auth, Shop, Sales, Credit, Inventory, Analytics, and Subscriptions.
*   **Payment Integrations:** Built-in support for Mpesa, Airtel, and Africa's Talking.
*   **Compliance & Reporting:** Tools to help small shops stay compliant with local regulations.

## 🛠 Tech Stack

### Frontend (Mobile/Web/Desktop)
*   **Framework:** [Flutter](https://flutter.dev/)
*   **State Management:** [Riverpod](https://riverpod.dev/)
*   **Networking:** [Dio](https://pub.dev/packages/dio)
*   **Database (Local):** [sqflite](https://pub.dev/packages/sqflite)
*   **UI Components:** Material Design, `fl_chart` for analytics, `mobile_scanner` for barcodes.

### Backend (Microservices)
*   **Language:** [Python 3.12+](https://www.python.org/)
*   **Framework:** [FastAPI](https://fastapi.tiangolo.com/)
*   **Database:** [PostgreSQL](https://www.postgresql.org/) with [SQLAlchemy](https://www.sqlalchemy.org/) ORM.
*   **Migration:** [Alembic](https://alembic.sqlalchemy.org/)
*   **Caching/Messaging:** [Redis](https://redis.io/)
*   **Authentication:** JWT (PyJWT)

### Infrastructure & DevOps
*   **Containerization:** Docker & Docker Compose
*   **Orchestration:** Kubernetes (k8s)
*   **CI/CD:** GitHub Actions

## 📁 Project Structure

```text
ssmcs_app/
├── lib/                  # Flutter application source code
├── auth_api/             # Authentication service
├── shop_api/             # Shop management service
├── sales_api/            # Sales tracking service
├── credit_api/           # Credit & Debt management service
├── inventory_api/        # Inventory management service
├── analytics_api/        # Business intelligence & reports
├── subscription_api/     # User subscription management
├── k8s/                  # Kubernetes manifests
├── docker/               # Docker configurations
└── scripts/              # Utility scripts for development and deployment
```

## 🏁 Getting Started

### Prerequisites
*   Flutter SDK (>=3.3.0)
*   Python 3.12+
*   Docker & Docker Compose (optional, for local backend setup)

### Mobile App Setup
1.  Navigate to the root directory.
2.  Install dependencies:
    ```bash
    flutter pub get
    ```
3.  Run the app:
    ```bash
    flutter run
    ```

### Backend Setup
1.  Create a virtual environment:
    ```bash
    python -m venv .venv
    source .venv/bin/activate  # On Windows: .venv\Scripts\activate
    ```
2.  Install dependencies:
    ```bash
    pip install -r requirements.txt
    ```
3.  Configure environment variables in a `.env` file (refer to `.env.example`).
4.  Start the services using Docker Compose:
    ```bash
    docker-compose up --build
    ```

## 📄 License

This project is proprietary and confidential. Unauthorized copying of this file, via any medium, is strictly prohibited.
