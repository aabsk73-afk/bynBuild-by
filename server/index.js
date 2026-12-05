const express = require('express');
const multer = require('multer');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const PORT = process.env.PORT || 3000;
const MAX_MB = Number(process.env.MAX_MB || 100);
const DATA_DIR = process.env.DATA_DIR || path.join(__dirname, 'data');
const UPLOAD_DIR = path.join(DATA_DIR, 'uploads');
const DB_FILE = path.join(DATA_DIR, 'files.json');

fs.mkdirSync(UPLOAD_DIR, { recursive: true });

let db = [];
try {
  db = JSON.parse(fs.readFileSync(DB_FILE, 'utf8'));
} catch {
  db = [];
}

function saveDb() {
  const tmp = DB_FILE + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(db));
  fs.renameSync(tmp, DB_FILE);
}

function cleanName(name) {
  const base = path
    .basename(String(name || ''))
    .replace(/[\x00-\x1f\x7f]/g, '')
    .trim();
  return (base || 'file').slice(0, 200);
}

const upload = multer({
  storage: multer.diskStorage({
    destination: UPLOAD_DIR,
    filename: (req, file, cb) => cb(null, crypto.randomUUID()),
  }),
  limits: { fileSize: MAX_MB * 1024 * 1024, files: 1 },
});

const app = express();

app.get('/health', (req, res) => res.json({ ok: true }));

app.get('/api/files', (req, res) => res.json(db));

app.post('/api/upload', (req, res) => {
  upload.single('file')(req, res, (err) => {
    if (err) {
      if (err.code === 'LIMIT_FILE_SIZE') {
        return res
          .status(413)
          .json({ error: `الحد الأقصى للملف ${MAX_MB} ميغابايت` });
      }
      return res.status(400).json({ error: 'فشل الرفع' });
    }
    if (!req.file) return res.status(400).json({ error: 'لم يتم إرسال ملف' });

    // اسم الملف يصل كـ latin1 من multer، فنعيد ترميزه إلى UTF-8 احتياطًا
    const fallback = Buffer.from(req.file.originalname, 'latin1').toString('utf8');
    const item = {
      id: req.file.filename,
      name: cleanName(req.body.name || fallback),
      size: req.file.size,
      uploadedAt: new Date().toISOString(),
    };
    db.unshift(item);
    saveDb();
    res.status(201).json(item);
  });
});

app.get('/api/files/:id/download', (req, res) => {
  const item = db.find((f) => f.id === req.params.id);
  if (!item) return res.status(404).json({ error: 'الملف غير موجود' });

  const filePath = path.join(UPLOAD_DIR, item.id);
  if (!fs.existsSync(filePath)) {
    return res.status(404).json({ error: 'الملف غير موجود على الخادم' });
  }
  res.download(filePath, item.name, (err) => {
    if (err && !res.headersSent) {
      res.status(500).json({ error: 'فشل التنزيل' });
    }
  });
});

app.listen(PORT, () => console.log(`Server running on port ${PORT}`));
