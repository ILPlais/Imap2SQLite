SELECT SUBSTR(emails.sender_address, INSTR(emails.sender_address, '@')) AS Domain, COUNT(*)
FROM emails
GROUP BY Domain
ORDER BY COUNT(*) DESC
LIMIT 10;
