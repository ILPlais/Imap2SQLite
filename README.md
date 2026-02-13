# Imap2SQLite

Exports all emails from an IMAP account to a SQLite database.

## Features

- IMAP connection with SSL/TLS support
- Export all folders or select specific folders
- Storage of **raw sources** ([RFC 822](https://datatracker.ietf.org/doc/html/rfc822)) of each email
- Extraction of **metadata**: Message-ID, subject, sender, sent date
- Extraction of **recipients** (From, To, Cc, Bcc, Reply-To) with names and addresses
- Extraction of **attachment list** with filename, MIME type and size
- Extraction of message **body** in plain text and HTML
- Duplicate detection based on Message-ID (incremental mode)
- Configurable batch processing
- Automatic decoding of MIME headers ([RFC 2047](https://datatracker.ietf.org/doc/html/rfc2047)) and character encodings

## Prerequisites

- Python 3.10+
- Python dependencies listed in `requirements.txt`

## Installation

### Clone the repository

```bash
git clone https://github.com/votre-utilisateur/Imap2SQLite.git
cd Imap2SQLite
```

### Create your virtual environment

You can create your virtual environment with Python:

**Under Linux or macOS:**

```bash
python3 -m venv .venv
```

**Under Windows:**

```powershell
python -m venv .venv
```

### Switch on your new virtual environment

**Under Linux or macOS:**

```bash
source .venv/bin/activate
```

**Under Windows:**

 - In **PowerShell**:
	```powershell
	.\.venv\Scripts\Activate.ps1
	```

 - In **Command Prompt**:
	```batch
	.venv\Scripts\activate.bat
	```
### Install libraries

You can install the required libraries using **pip**:

```
pip install --require-virtualenv --requirement=requirements.txt
```

## Configuration

Copy the example configuration file and adapt it:

```bash
cp config.example.ini config.ini
```

Edit `config.ini` with your settings:

```ini
[imap]
host = imap.example.com
port = 993
ssl = true
user = user@example.com
password = your_password
# Folders to export (comma-separated). Empty = all folders.
folders =

[options]
database_path = emails.db
batch_size = 100
skip_existing = true
```

## Usage

```bash
# Standard run
python imap2sqlite.py

# With a custom configuration file
python imap2sqlite.py -c /path/to/config.ini

# Verbose mode
python imap2sqlite.py -v
```

## Database schema

### Entity Relationship Diagrams

```mermaid
---
title: imap2sqlite
---
erDiagram
	folders |o--o{ folders : parent
	folders ||--o{ emails : contains

	emails ||--o{ email_references : has
	emails ||--o{ recipients : has
	emails ||--o{ headers : has
	emails ||--o{ attachments : has

	folders {
		INTEGER id           PK
		TEXT    name
		TEXT    full_path    UK
		INTEGER parent_id    FK
		TEXT    delimiter
	}

	emails {
		INTEGER id              PK
		TEXT    message_id
		INTEGER folder_id       FK
		TEXT    subject
		TEXT    sender_name
		TEXT    sender_address
		TEXT    date_sent
		TEXT    in_reply_to
		TEXT    body_text
		TEXT    body_html
		BLOB    raw_source
		TEXT    created_at
	}

	email_references {
		INTEGER id                    PK
		INTEGER email_id              FK
		TEXT    referenced_message_id
		INTEGER position
	}

	recipients {
		INTEGER id       PK
		INTEGER email_id FK
		TEXT    type
		TEXT    name
		TEXT    address
	}

	headers {
		INTEGER id          PK
		INTEGER email_id    FK
		TEXT    field_name
		TEXT    field_value
	}

	attachments {
		INTEGER id           PK
		INTEGER email_id     FK
		TEXT    filename
		TEXT    content_type
		INTEGER size
	}
```

### Table `folders`

Stores the IMAP folder tree. Each folder references its parent via `parent_id`, forming a hierarchy.

| Column    | Type    | Description                                     |
|-----------|---------|-------------------------------------------------|
| id        | INTEGER | Auto-increment primary key                      |
| name      | TEXT    | Folder leaf name (e.g. `Subfolder`)             |
| full_path | TEXT    | Full IMAP path (e.g. `INBOX/Subfolder`), unique |
| parent_id | INTEGER | Reference to parent `folders.id` (NULL = root)  |
| delimiter | TEXT    | IMAP hierarchy delimiter (e.g. `/` or `.`)      |

### Table `emails`

| Column         | Type    | Description                                      |
| -------------- | ------- | ------------------------------------------------ |
| id             | INTEGER | Auto-increment primary key                       |
| message_id     | TEXT    | Message-ID header                                |
| folder_id      | INTEGER | Reference to `folders.id`                        |
| subject        | TEXT    | Message subject                                  |
| sender_name    | TEXT    | Sender name                                      |
| sender_address | TEXT    | Sender address                                   |
| date_sent      | TEXT    | Sent date (UTC, ISO 8601)                        |
| in_reply_to    | TEXT    | Message-ID from the In-Reply-To header (indexed) |
| body_text      | TEXT    | Plain text body                                  |
| body_html      | TEXT    | HTML body                                        |
| raw_source     | BLOB    | Complete raw source (RFC822)                     |
| created_at     | TEXT    | Insertion date in database                       |

Threading relationships are stored as Message-ID strings, not as foreign keys
to `emails.id`. This means **deleting an email never cascades to related emails**
in the conversation thread. You can reconstruct threads by joining on
`emails.message_id = emails.in_reply_to` or via the `email_references` table.

### Table `email_references`

Stores the ordered list of Message-IDs from the `References` header. Each row
links a stored email to a referenced Message-ID, preserving the conversation chain.

| Column                | Type    | Description                                 |
|-----------------------|---------|---------------------------------------------|
| id                    | INTEGER | Auto-increment primary key                  |
| email_id              | INTEGER | Reference to `emails.id` (CASCADE on delete)|
| referenced_message_id | TEXT    | Message-ID from the References header       |
| position              | INTEGER | 0-based position in the References chain    |

When an email record is deleted, its `email_references` rows are cascaded.
However, because `referenced_message_id` is a plain string (not a FK to
`emails.id`), **deleting an email does not affect other emails that reference
it or that it references**.

### Table `recipients`

| Column   | Type    | Description                             |
|----------|---------|-----------------------------------------|
| id       | INTEGER | Auto-increment primary key              |
| email_id | INTEGER | Reference to `emails.id`                |
| type     | TEXT    | Type: From, To, Cc, Bcc, Reply-To       |
| name     | TEXT    | Recipient name                          |
| address  | TEXT    | Recipient email address                 |

### Table `headers`

Stores additional email headers not already managed in dedicated columns or
tables. Headers like Subject, From, To, Cc, Bcc, Reply-To, Date, Message-ID,
In-Reply-To and References are excluded (they are stored in their respective
columns/tables).

| Column      | Type    | Description                                          |
|-------------|---------|------------------------------------------------------|
| id          | INTEGER | Auto-increment primary key                           |
| email_id    | INTEGER | Reference to `emails.id` (CASCADE on delete)         |
| field_name  | TEXT    | Header field name (e.g. `X-Mailer`, `DKIM-Signature`)|
| field_value | TEXT    | Decoded header value                                 |

### Table `attachments`

| Column      | Type    | Description                          |
|-------------|---------|--------------------------------------|
| id          | INTEGER | Auto-increment primary key           |
| email_id    | INTEGER | Reference to `emails.id`             |
| filename    | TEXT    | Attached file name                   |
| content_type| TEXT    | MIME type (e.g. `application/pdf`)   |
| size        | INTEGER | Size in bytes                        |

## License

See the [LICENSE](LICENSE) file.
