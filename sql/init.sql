-- Corp Wars — инициализация базы данных
-- Выполните один раз при первом развёртывании.

CREATE DATABASE IF NOT EXISTS open77 CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE open77;

-- Игроки
CREATE TABLE IF NOT EXISTS players (
    identifier VARCHAR(64) PRIMARY KEY,
    name VARCHAR(64) NOT NULL,
    money BIGINT DEFAULT 5000,
    level INT DEFAULT 1,
    xp BIGINT DEFAULT 0,
    corporation VARCHAR(32) DEFAULT 'Independent',
    corp_rank INT DEFAULT 1,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Инвентарь игроков
CREATE TABLE IF NOT EXISTS player_inventory (
    id INT AUTO_INCREMENT PRIMARY KEY,
    identifier VARCHAR(64) NOT NULL,
    item_name VARCHAR(64) NOT NULL,
    item_count INT DEFAULT 1,
    meta JSON,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (identifier) REFERENCES players(identifier) ON DELETE CASCADE,
    INDEX idx_identifier (identifier)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Корпоративные счета
CREATE TABLE IF NOT EXISTS society_accounts (
    corporation VARCHAR(32) PRIMARY KEY,
    balance BIGINT DEFAULT 0,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Начальные балансы корпораций
INSERT IGNORE INTO society_accounts (corporation, balance) VALUES
('Arasaka', 1000000),
('Militech', 1000000),
('Kang Tao', 1000000),
('Zetatech', 1000000),
('Biotechnica', 1000000),
('Independent', 0);

-- Логи событий сервера
CREATE TABLE IF NOT EXISTS server_logs (
    id INT AUTO_INCREMENT PRIMARY KEY,
    event_type VARCHAR(64),
    identifier VARCHAR(64),
    message TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;