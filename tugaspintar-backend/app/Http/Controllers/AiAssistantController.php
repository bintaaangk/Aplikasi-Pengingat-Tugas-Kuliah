<?php

namespace App\Http\Controllers;

use App\Models\Tugas;
use App\Models\MataKuliah;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Http;
use Carbon\Carbon;

class AiAssistantController extends Controller
{
    /**
     * Endpoint REST API: POST /api/ai-assistant/ask
     * Asisten AI Belajar serbaguna (seperti Gemini):
     * - Bisa ditanya bebas apa saja (materi kuliah, cek kebenaran jawaban tugas, coding, makalah, umum).
     * - Menggunakan Google Gemini API jika GEMINI_API_KEY tersedia di .env, dengan fallback cerdas jika offline.
     */
    public function ask(Request $request)
    {
        $request->validate([
            'question' => 'nullable|string|max:4000',
            'history' => 'nullable|array|max:12',
            'attachment_base64' => 'nullable|string',
            'attachment_mime' => 'nullable|string|max:120',
            'attachment_name' => 'nullable|string|max:255',
        ]);

        $user = $request->user();
        $questionRaw = trim((string) $request->input('question', ''));
        $attachmentBase64 = $request->input('attachment_base64');
        $attachmentMime = trim((string) $request->input('attachment_mime', ''));
        $attachmentName = trim((string) $request->input('attachment_name', ''));

        if ($questionRaw === '' && !empty($attachmentBase64)) {
            $questionRaw = 'Tolong periksa dan evaluasi hasil tugas pada lampiran ini apakah sudah betul atau perlu diperbaiki.';
        }
        if ($questionRaw === '') {
            return response()->json(['message' => 'Pertanyaan atau lampiran wajib diisi.'], 422);
        }

        $q = strtolower($questionRaw);
        $history = $request->input('history', []);

        try {
            $now = $request->filled('client_now')
                ? Carbon::parse($request->input('client_now'))
                : Carbon::now('Asia/Makassar');
        } catch (\Exception $e) {
            $now = Carbon::now('Asia/Makassar');
        }

        // Ambil data tugas & matkul sebagai konteks opsional untuk AI
        $semuaTugasDb = Tugas::where('user_id', $user->id)->get();
        $semuaMatkulDb = MataKuliah::where('user_id', $user->id)->get();

        $daftarTugas = [];
        foreach ($semuaTugasDb as $item) {
            $deadlineDt = $this->parseDeadline($item->tanggal_deadline, $item->waktu_deadline, $now->timezone);
            $status = trim((string) ($item->status ?? 'Belum Selesai'));
            $isSelesai = strtolower($status) === 'selesai';
            $matkul = trim((string) ($item->sumber ?? 'Umum'));
            if ($matkul === '' || strtolower($matkul) === 'manual') {
                $matkul = 'Umum';
            }

            $daftarTugas[] = [
                'id' => $item->id,
                'judul' => (string) $item->judul,
                'deskripsi' => (string) ($item->deskripsi ?? '-'),
                'sumber' => $matkul,
                'tanggal_deadline' => (string) ($item->tanggal_deadline ?? '-'),
                'pengingat' => (string) ($item->pengingat ?? '-'),
                'prioritas' => (string) ($item->prioritas ?? 'Sedang'),
                'status' => $status,
                'is_selesai' => $isSelesai,
                'bukti_laporan' => $item->bukti_laporan,
                'bukti_foto' => $item->bukti_foto,
                'deadline_carbon' => $deadlineDt,
                'deadline_timestamp' => $deadlineDt ? $deadlineDt->timestamp : PHP_INT_MAX,
            ];
        }

        usort($daftarTugas, fn($a, $b) => $a['deadline_timestamp'] <=> $b['deadline_timestamp']);
        $tugasBelumSelesai = array_values(array_filter($daftarTugas, fn($t) => !$t['is_selesai']));
        $tugasSelesai = array_values(array_filter($daftarTugas, fn($t) => $t['is_selesai']));

        // 1. Coba panggil Google Gemini API terlebih dahulu jika GEMINI_API_KEY tersedia
        $geminiKey = trim((string) env('GEMINI_API_KEY', ''));
        if ($geminiKey !== '') {
            $geminiAnswer = $this->askGemini($geminiKey, $questionRaw, $history, $user->name, $tugasBelumSelesai, $now, $attachmentBase64, $attachmentMime);
            if ($geminiAnswer !== null) {
                return response()->json([
                    'status' => 'success',
                    'question' => $questionRaw,
                    'intent' => 'gemini_general_ai',
                    'answer' => $geminiAnswer,
                    'matched_tasks' => [],
                    'summary' => [
                        'total_tugas' => count($daftarTugas),
                        'belum_selesai' => count($tugasBelumSelesai),
                        'selesai' => count($tugasSelesai),
                    ],
                ], 200);
            }
        }

        // 2. Jika pertanyaan berupa cek/koreksi jawaban tugas atau pertanyaan belajar bebas (Fallback Cerdas)
        if (!empty($attachmentBase64) || $this->isAnswerReviewOrGeneralQuestion($q)) {
            $answer = $this->buildSmartStudyFallback($questionRaw, $q, $geminiKey === '', $attachmentBase64, $attachmentMime, $attachmentName);
            return response()->json([
                'status' => 'success',
                'question' => $questionRaw,
                'intent' => 'study_review_ai',
                'answer' => $answer,
                'matched_tasks' => [],
                'summary' => [
                    'total_tugas' => count($daftarTugas),
                    'belum_selesai' => count($tugasBelumSelesai),
                    'selesai' => count($tugasSelesai),
                ],
            ], 200);
        }

        // 3. Fallback pertanyaan spesifik jadwal/daftar tugas dari database
        $intent = $this->detectIntent($q, $semuaMatkulDb, $daftarTugas);
        $result = $this->buildGroundedAnswer(
            $intent,
            $questionRaw,
            $q,
            $now,
            $daftarTugas,
            $tugasBelumSelesai,
            $tugasSelesai,
            $semuaMatkulDb
        );

        $matchedTasksClean = array_map(function ($t) {
            unset($t['deadline_carbon'], $t['deadline_timestamp'], $t['is_selesai']);
            return $t;
        }, $result['matched_tasks']);

        return response()->json([
            'status' => 'success',
            'question' => $questionRaw,
            'intent' => $result['intent'],
            'answer' => $result['answer'],
            'matched_tasks' => array_values($matchedTasksClean),
            'summary' => [
                'total_tugas' => count($daftarTugas),
                'belum_selesai' => count($tugasBelumSelesai),
                'selesai' => count($tugasSelesai),
            ],
        ], 200);
    }

    private function askGemini(string $apiKey, string $question, array $history, string $userName, array $tugasAktif, Carbon $now, ?string $attachmentBase64 = null, string $attachmentMime = ''): ?string
    {
        try {
            $ringkasanTugas = '';
            foreach (array_slice($tugasAktif, 0, 8) as $t) {
                $ringkasanTugas .= "- {$t['judul']} ({$t['sumber']}, deadline: {$t['tanggal_deadline']})\n";
            }
            if ($ringkasanTugas === '') {
                $ringkasanTugas = "Tidak ada tugas aktif saat ini.";
            }

            $systemPrompt = "Kamu adalah TugasPintar AI, asisten belajar & pembimbing akademik cerdas untuk mahasiswa bernama {$userName} (seperti Google Gemini). "
                . "Pengguna bebas bertanya apa saja: mengecek apakah jawaban tugas mereka (baik teks, foto tulisan tangan, gambar, maupun file dokumen/kode) sudah betul atau perlu diperbaiki, meminta penjelasan materi kuliah, debugging kode, matematika, membuat kerangka makalah, hingga diskusi umum. "
                . "Berikan jawaban yang akurat, terstruktur, ramah, dan mudah dipahami dalam bahasa yang digunakan pengguna. "
                . "Jika pengguna melampirkan foto/gambar/dokumen tugas, baca isinya dengan teliti lalu jelaskan bagian yang sudah benar, bagian yang kurang tepat, serta saran perbaikannya.\n\n"
                . "Konteks waktu sekarang: {$now->format('Y-m-d H:i')}\n"
                . "Daftar tugas aktif mahasiswa saat ini (gunakan hanya jika relevan dengan pertanyaan):\n{$ringkasanTugas}";

            $contents = [];
            foreach ($history as $msg) {
                if (!is_array($msg) || empty($msg['text'])) continue;
                $role = ($msg['isUser'] ?? false) ? 'user' : 'model';
                $contents[] = [
                    'role' => $role,
                    'parts' => [['text' => (string) $msg['text']]],
                ];
            }

            $userParts = [['text' => $question]];
            if (!empty($attachmentBase64) && $attachmentMime !== '') {
                $userParts[] = [
                    'inline_data' => [
                        'mime_type' => $attachmentMime,
                        'data' => $attachmentBase64,
                    ],
                ];
            }

            $contents[] = [
                'role' => 'user',
                'parts' => $userParts,
            ];

            $response = Http::timeout(30)->post(
                "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key={$apiKey}",
                [
                    'system_instruction' => [
                        'parts' => [['text' => $systemPrompt]],
                    ],
                    'contents' => $contents,
                    'generationConfig' => [
                        'temperature' => 0.7,
                        'maxOutputTokens' => 1500,
                    ],
                ]
            );

            if ($response->successful()) {
                $data = $response->json();
                $text = $data['candidates'][0]['content']['parts'][0]['text'] ?? null;
                if (is_string($text) && trim($text) !== '') {
                    return trim($text);
                }
            }
        } catch (\Throwable $e) {
            // Fallback jika gagal koneksi ke Gemini
        }
        return null;
    }

    private function isAnswerReviewOrGeneralQuestion(string $q): bool
    {
        $taskOnlyKeywords = ['daftar tugas', 'list tugas', 'tugas apa saja', 'berapa tugas', 'tugas yang belum', 'tugas yang sudah', 'mata kuliah apa'];
        foreach ($taskOnlyKeywords as $kw) {
            if (str_contains($q, $kw)) {
                return false;
            }
        }
        return true;
    }

    private function buildSmartStudyFallback(string $questionRaw, string $q, bool $missingKey, ?string $attachmentBase64 = null, string $attachmentMime = '', string $attachmentName = ''): string
    {
        if (!empty($attachmentBase64)) {
            $labelFile = $attachmentName !== '' ? $attachmentName : ($attachmentMime !== '' ? $attachmentMime : 'lampiran');
            $isTextFile = str_starts_with($attachmentMime, 'text/') ||
                preg_match('/\.(txt|md|csv|json|dart|php|py|js|html|css|sql)$/i', $labelFile) === 1;

            if ($isTextFile) {
                $decodedText = (string) base64_decode($attachmentBase64);
                $lineCount = substr_count($decodedText, "\n") + 1;
                $wordCount = str_word_count(strip_tags($decodedText));
                $msg = "📄 **File `{$labelFile}` Berhasil Diterima**\n\n"
                    . "• **Jumlah Baris:** {$lineCount} baris (~{$wordCount} kata)\n"
                    . "• **Pemeriksaan Awal:** Struktur file teks/kode kamu sudah terbaca oleh server. Pastikan seluruh bagian jawaban menjawab poin-poin utama soal dosen serta tidak ada sintaks yang terpotong.";
                if ($missingKey) {
                    $msg .= "\n\n💡 *Tips:* Tambahkan `GEMINI_API_KEY` gratis dari Google AI Studio di file `.env` agar AI bisa membaca & mengoreksi isi file secara mendalam layaknya Google Gemini.";
                }
                return $msg;
            }

            $msg = "🖼️ **Lampiran `{$labelFile}` Berhasil Diterima**\n\n"
                . "Foto/gambar/dokumen hasil tugasmu sudah berhasil dikirim ke server AI.";
            if ($missingKey) {
                $msg .= "\n\n⚠️ Untuk menganalisis dan membaca isi foto/gambar/PDF secara visual layaknya **Google Gemini**, pastikan `GEMINI_API_KEY=...` sudah diisi di file `.env` backend.";
            }
            return $msg;
        }

        $isReview = str_contains($q, 'betul') || str_contains($q, 'benar') || str_contains($q, 'salah') ||
            str_contains($q, 'koreksi') || str_contains($q, 'cek') || str_contains($q, 'periksa') ||
            str_contains($q, 'review') || str_contains($q, 'menurutmu') || strlen($questionRaw) > 80;

        if ($isReview) {
            $wordCount = str_word_count(strip_tags($questionRaw));
            $hasCode = str_contains($questionRaw, '{') || str_contains($questionRaw, ';') || str_contains($questionRaw, 'def ') || str_contains($questionRaw, 'function ');
            $hasMath = preg_match('/[0-9]+\s*[\+\-\*\/\=]\s*[0-9]+/', $questionRaw) === 1;

            $feedback = "📝 **Evaluasi Awal Jawaban / Pertanyaan Kamu**\n\n";
            if ($hasCode) {
                $feedback .= "• **Jenis:** Potongan Kode / Pemrograman\n";
                $feedback .= "• **Pengecekan Dasar:** Pastikan penutup kurung `{}` / `()`, titik koma `;`, serta alur kondisi `if/else` atau perulangan sudah sesuai dengan studi kasus tugasmu. Coba jalankan *test case* dengan input kosong dan input normal untuk memastikan tidak ada *runtime error*.\n";
            } elseif ($hasMath) {
                $feedback .= "• **Jenis:** Perhitungan / Logika Matematika\n";
                $feedback .= "• **Pengecekan Dasar:** Periksa kembali urutan operasi (kurung, kali/bagi, baru tambah/kurang) serta satuan akhir yang diminta oleh soal dosen.\n";
            } else {
                $feedback .= "• **Panjang Teks:** ~$wordCount kata\n";
                $feedback .= "• **Pengecekan Struktur:** Pastikan jawabanmu sudah memuat: (1) Jawaban inti di kalimat awal, (2) Alasan/penjelasan pendukung atau teori yang relevan, dan (3) Contoh atau kesimpulan singkat.\n";
            }

            if ($missingKey) {
                $feedback .= "\n💡 *Tips:* Untuk mendapatkan koreksi jawaban mendalam otomatis seperti **Google Gemini** pada semua mata kuliah, tambahkan `GEMINI_API_KEY` gratis dari Google AI Studio ke file `.env` backend.";
            }
            return $feedback;
        }

        $msg = "Halo! Saya **TugasPintar AI** ✨\n\n"
            . "Kamu bisa bertanya apa saja kepada saya — mulai dari mengecek apakah jawaban tugasmu sudah betul, meminta penjelasan materi kuliah, debugging kode, hingga berdiskusi ide makalah.\n\n"
            . "Silakan tempelkan teks jawaban, soal, atau pertanyaan lengkapmu di kolom chat di bawah ini!";

        if ($missingKey) {
            $msg .= "\n\n💡 *Catatan Sistem:* Agar AI dapat menjawab pertanyaan bebas layaknya Gemini secara penuh, tambahkan `GEMINI_API_KEY=...` di file `.env` backend.";
        }
        return $msg;
    }

    private function parseDeadline($tanggalDeadline, $waktuDeadline, $timezone): ?Carbon
    {
        $raw = trim((string) ($tanggalDeadline ?? ''));
        if ($raw === '' || $raw === '-') {
            return null;
        }
        try {
            if (!empty($waktuDeadline) && strpos($raw, ':') === false) {
                $raw .= ' ' . trim((string) $waktuDeadline);
            }
            return Carbon::parse($raw, $timezone);
        } catch (\Exception $e) {
            return null;
        }
    }

    private function detectIntent(string $q, $semuaMatkulDb, array $daftarTugas): array
    {
        // Cek apakah bertanya tentang mata kuliah spesifik
        if (preg_match('/(?:mata\s*kuliah|matkul|pelajaran|kuliah)\s+([a-zA-Z0-9\s\-\_\.]+)/i', $q, $matches)) {
            $candidate = trim($matches[1]);
            $candidate = preg_replace('/\b(apa\s+saja|apa|yang\s+ada|saya|aku|ku|minggu\s+ini|besok|hari\s+ini|belum\s+selesai|dong|ya|tolong)\b/i', '', $candidate);
            $candidate = trim($candidate, " ?.!,'\"");
            if ($candidate !== '') {
                return ['type' => 'matkul', 'course_query' => $candidate];
            }
        }

        // Cek apakah menyebut nama mata kuliah yang ada di database pengguna
        $knownCourses = [];
        foreach ($semuaMatkulDb as $mk) {
            $rawName = (string) ($mk->nama_matkul ?? '');
            $cleanName = explode('|', $rawName)[0];
            if (trim($cleanName) !== '') {
                $knownCourses[] = trim($cleanName);
            }
        }
        foreach ($daftarTugas as $t) {
            if (!empty($t['sumber']) && $t['sumber'] !== 'Umum') {
                $knownCourses[] = $t['sumber'];
            }
        }
        $knownCourses = array_unique($knownCourses);
        foreach ($knownCourses as $courseName) {
            if (strlen($courseName) >= 3 && stripos($q, strtolower($courseName)) !== false) {
                if (preg_match('/\b(tampilkan|tugas|lihat|cari|ada|apa)\b/i', $q)) {
                    return ['type' => 'matkul', 'course_query' => $courseName];
                }
            }
        }

        // Cek apakah bertanya tugas besok
        if (preg_match('/\b(besok|esok)\b/i', $q)) {
            return ['type' => 'besok'];
        }

        // Cek apakah bertanya tugas hari ini
        if (preg_match('/\b(hari\s+ini|malam\s+ini|siang\s+ini|sore\s+ini|sekarang)\b/i', $q)) {
            return ['type' => 'hari_ini'];
        }

        // Cek apakah bertanya tugas minggu ini / pekan ini
        if (preg_match('/\b(minggu\s+ini|pekan\s+ini|seminggu|7\s+hari)\b/i', $q)) {
            return ['type' => 'minggu_ini'];
        }

        // Cek apakah bertanya deadline paling dekat / mendesak
        if (preg_match('/\b(paling\s+dekat|terdekat|paling\s+mendesak|mendesak|duluan|prioritas|segera|paling\s+cepat)\b/i', $q)) {
            return ['type' => 'deadline_terdekat'];
        }

        // Cek apakah bertanya jumlah / berapa tugas yang belum selesai
        if (preg_match('/\b(berapa|jumlah|total)\b/i', $q) && preg_match('/\b(belum\s+selesai|pending|aktif|tersisa|kurang|tugas)\b/i', $q)) {
            if (preg_match('/\b(sudah\s+selesai|beres|tuntas)\b/i', $q) && !preg_match('/\b(belum)\b/i', $q)) {
                return ['type' => 'tugas_selesai'];
            }
            return ['type' => 'jumlah_belum_selesai'];
        }

        if (preg_match('/\b(belum\s+selesai|pending|belum\s+dikerjakan|belum\s+dikumpul)\b/i', $q)) {
            return ['type' => 'jumlah_belum_selesai'];
        }

        // Cek apakah bertanya tugas yang sudah selesai
        if (preg_match('/\b(sudah\s+selesai|selesai|riwayat|tuntas)\b/i', $q)) {
            return ['type' => 'tugas_selesai'];
        }

        // Cek apakah bertanya tugas yang terlambat / lewat deadline
        if (preg_match('/\b(terlambat|telat|lewat\s+deadline|overdue|hangus)\b/i', $q)) {
            return ['type' => 'terlambat'];
        }

        // Default: rangkuman semua tugas aktif
        return ['type' => 'semua_tugas'];
    }

    private function buildGroundedAnswer(
        array $intent,
        string $questionRaw,
        string $q,
        Carbon $now,
        array $daftarTugas,
        array $tugasBelumSelesai,
        array $tugasSelesai,
        $semuaMatkulDb
    ): array {
        $type = $intent['type'];
        $startOfToday = $now->copy()->startOfDay();
        $endOfToday = $now->copy()->endOfDay();
        $startOfTomorrow = $now->copy()->addDay()->startOfDay();
        $endOfTomorrow = $now->copy()->addDay()->endOfDay();
        $endOfWeek = $now->copy()->addDays(7)->endOfDay();

        // JIKA SAMA SEKALI BELUM ADA TUGAS DI DATABASE
        if (count($daftarTugas) === 0) {
            return [
                'intent' => $type,
                'answer' => 'Berdasarkan data di Cloud Database saat ini, kamu belum memiliki data tugas sama sekali (0 tugas). Silakan tambahkan tugas terlebih dahulu di halaman Tambah Tugas.',
                'matched_tasks' => [],
            ];
        }

        switch ($type) {
            case 'minggu_ini': {
                $tugasMingguIni = array_values(array_filter($tugasBelumSelesai, function ($t) use ($startOfToday, $endOfWeek) {
                    $dt = $t['deadline_carbon'];
                    if (!$dt) return false;
                    return $dt->betweenIncluded($startOfToday, $endOfWeek);
                }));

                $jumlah = count($tugasMingguIni);
                if ($jumlah === 0) {
                    $totalPending = count($tugasBelumSelesai);
                    $extra = $totalPending > 0
                        ? " Namun, kamu memiliki {$this->angkaKeKata($totalPending)} tugas aktif lainnya di luar rentang minggu ini."
                        : " Semua tugasmu sudah selesai!";
                    return [
                        'intent' => 'minggu_ini',
                        'answer' => "Kamu tidak memiliki tugas yang harus dikumpulkan minggu ini berdasarkan data tugasmu.$extra",
                        'matched_tasks' => $tugasBelumSelesai,
                    ];
                }

                $kataJumlah = $this->angkaKeKata($jumlah);
                $rincianKalimat = [];
                foreach ($tugasMingguIni as $idx => $t) {
                    $frasaTugas = $this->formatFrasaTugasMatkul($t);
                    $frasaWaktu = $this->formatWaktuDeadlineNatural($t['deadline_carbon'], $now, $idx === 0);
                    $rincianKalimat[] = ($idx === 0 ? ucfirst($frasaTugas) : $frasaTugas) . ' ' . $frasaWaktu;
                }

                $gabunganRincian = $this->gabungKalimatList($rincianKalimat);
                $jawaban = "Kamu memiliki {$kataJumlah} tugas minggu ini. {$gabunganRincian}.";

                return [
                    'intent' => 'minggu_ini',
                    'answer' => $jawaban,
                    'matched_tasks' => $tugasMingguIni,
                ];
            }

            case 'besok': {
                $tugasBesok = array_values(array_filter($tugasBelumSelesai, function ($t) use ($startOfTomorrow, $endOfTomorrow) {
                    $dt = $t['deadline_carbon'];
                    if (!$dt) return false;
                    return $dt->betweenIncluded($startOfTomorrow, $endOfTomorrow);
                }));

                $jumlah = count($tugasBesok);
                if ($jumlah === 0) {
                    $terdekatInfo = '';
                    if (count($tugasBelumSelesai) > 0) {
                        $terdekat = $tugasBelumSelesai[0];
                        $frasaWaktu = $this->formatTanggalJamLengkap($terdekat['deadline_carbon']);
                        $terdekatInfo = " Tugas terdekatmu berikutnya adalah \"{$terdekat['judul']}\" (mata kuliah {$terdekat['sumber']}) dengan deadline {$frasaWaktu}.";
                    }
                    return [
                        'intent' => 'besok',
                        'answer' => "Kamu tidak memiliki tugas yang deadline-nya besok ({$this->namaHariIndo($startOfTomorrow)}, {$startOfTomorrow->format('d/m/Y')}).{$terdekatInfo}",
                        'matched_tasks' => array_slice($tugasBelumSelesai, 0, 3),
                    ];
                }

                $kataJumlah = $this->angkaKeKata($jumlah);
                $rincian = [];
                foreach ($tugasBesok as $t) {
                    $jam = $t['deadline_carbon'] ? $t['deadline_carbon']->format('H.i') : '-';
                    $rincian[] = "tugas {$t['sumber']} (\"{$t['judul']}\") pukul {$jam}";
                }
                $gabungan = $this->gabungKalimatList($rincian);

                return [
                    'intent' => 'besok',
                    'answer' => "Kamu memiliki {$kataJumlah} tugas yang harus dikerjakan/dikumpulkan besok: {$gabungan}.",
                    'matched_tasks' => $tugasBesok,
                ];
            }

            case 'hari_ini': {
                $tugasHariIni = array_values(array_filter($tugasBelumSelesai, function ($t) use ($startOfToday, $endOfToday) {
                    $dt = $t['deadline_carbon'];
                    if (!$dt) return false;
                    return $dt->betweenIncluded($startOfToday, $endOfToday);
                }));

                $jumlah = count($tugasHariIni);
                if ($jumlah === 0) {
                    return [
                        'intent' => 'hari_ini',
                        'answer' => "Tidak ada tugas yang harus dikumpulkan hari ini ({$this->namaHariIndo($now)}, {$now->format('d/m/Y')}). Saat ini kamu memiliki total " . count($tugasBelumSelesai) . " tugas aktif yang belum selesai.",
                        'matched_tasks' => array_slice($tugasBelumSelesai, 0, 3),
                    ];
                }

                $kataJumlah = $this->angkaKeKata($jumlah);
                $rincian = [];
                foreach ($tugasHariIni as $t) {
                    $jam = $t['deadline_carbon'] ? $t['deadline_carbon']->format('H.i') : '-';
                    $rincian[] = "tugas {$t['sumber']} (\"{$t['judul']}\") pukul {$jam}";
                }

                return [
                    'intent' => 'hari_ini',
                    'answer' => "Kamu memiliki {$kataJumlah} tugas yang harus dikumpulkan hari ini: " . $this->gabungKalimatList($rincian) . ".",
                    'matched_tasks' => $tugasHariIni,
                ];
            }

            case 'deadline_terdekat': {
                if (count($tugasBelumSelesai) === 0) {
                    return [
                        'intent' => 'deadline_terdekat',
                        'answer' => 'Semua tugasmu sudah selesai! Saat ini tidak ada tugas aktif yang menunggu deadline.',
                        'matched_tasks' => [],
                    ];
                }

                // Cari tugas belum selesai yang masa tenggatnya paling dekat dari sekarang (prioritaskan yang belum lewat, atau yang paling dekat)
                $upcoming = array_values(array_filter($tugasBelumSelesai, function ($t) use ($now) {
                    return $t['deadline_carbon'] && $t['deadline_carbon']->greaterThanOrEqualTo($now);
                }));

                $terdekat = count($upcoming) > 0 ? $upcoming[0] : $tugasBelumSelesai[0];
                $dt = $terdekat['deadline_carbon'];
                $waktuStr = $dt ? $this->formatTanggalJamLengkap($dt) : $terdekat['tanggal_deadline'];
                $relatifStr = $dt ? $this->formatSelisihRelatif($dt, $now) : '';

                $jawaban = "Tugas yang deadline-nya paling dekat adalah \"{$terdekat['judul']}\" pada mata kuliah {$terdekat['sumber']}, yang harus dikumpulkan {$relatifStr} ({$waktuStr}).";

                if (count($upcoming) > 1) {
                    $kedua = $upcoming[1];
                    $dt2 = $kedua['deadline_carbon'];
                    $waktuStr2 = $dt2 ? $this->formatTanggalJamLengkap($dt2) : $kedua['tanggal_deadline'];
                    $jawaban .= " Setelah itu, ada tugas \"{$kedua['judul']}\" ({$kedua['sumber']}) dengan deadline {$waktuStr2}.";
                }

                return [
                    'intent' => 'deadline_terdekat',
                    'answer' => $jawaban,
                    'matched_tasks' => array_slice(count($upcoming) > 0 ? $upcoming : $tugasBelumSelesai, 0, 3),
                ];
            }

            case 'jumlah_belum_selesai': {
                $jmlBelum = count($tugasBelumSelesai);
                $jmlSelesai = count($tugasSelesai);

                if ($jmlBelum === 0) {
                    return [
                        'intent' => 'jumlah_belum_selesai',
                        'answer' => "Kamu memiliki 0 tugas yang belum selesai. Seluruh {$jmlSelesai} tugasmu tercatat sudah selesai di database!",
                        'matched_tasks' => [],
                    ];
                }

                $kataBelum = $this->angkaKeKata($jmlBelum);
                $rincian = [];
                foreach ($tugasBelumSelesai as $idx => $t) {
                    $frasaTugas = $this->formatFrasaTugasMatkul($t);
                    $frasaWaktu = $this->formatWaktuDeadlineNatural($t['deadline_carbon'], $now, $idx === 0);
                    $rincian[] = ($idx === 0 ? ucfirst($frasaTugas) : $frasaTugas) . ' ' . $frasaWaktu;
                }

                $jawaban = "Kamu memiliki {$kataBelum} ({$jmlBelum}) tugas yang belum selesai dan {$jmlSelesai} tugas yang sudah selesai. Rinciannya: " . $this->gabungKalimatList($rincian) . ".";

                return [
                    'intent' => 'jumlah_belum_selesai',
                    'answer' => $jawaban,
                    'matched_tasks' => $tugasBelumSelesai,
                ];
            }

            case 'matkul': {
                $courseQuery = strtolower(trim($intent['course_query'] ?? ''));
                $tugasMatkul = array_values(array_filter($daftarTugas, function ($t) use ($courseQuery) {
                    return stripos(strtolower($t['sumber']), $courseQuery) !== false
                        || stripos(strtolower($t['judul']), $courseQuery) !== false;
                }));

                if (count($tugasMatkul) === 0) {
                    return [
                        'intent' => 'matkul',
                        'answer' => "Berdasarkan data di Cloud Database, kamu tidak memiliki tugas untuk mata kuliah \"{$intent['course_query']}\" saat ini.",
                        'matched_tasks' => [],
                    ];
                }

                $aktifMatkul = array_values(array_filter($tugasMatkul, fn($t) => !$t['is_selesai']));
                $selesaiMatkul = array_values(array_filter($tugasMatkul, fn($t) => $t['is_selesai']));
                $namaMatkulAsli = $tugasMatkul[0]['sumber'];

                if (count($aktifMatkul) === 0) {
                    return [
                        'intent' => 'matkul',
                        'answer' => "Untuk mata kuliah {$namaMatkulAsli}, terdapat " . count($selesaiMatkul) . " tugas dan semuanya sudah selesai dikerjakan!",
                        'matched_tasks' => $tugasMatkul,
                    ];
                }

                $kataAktif = $this->angkaKeKata(count($aktifMatkul));
                $rincian = [];
                foreach ($aktifMatkul as $idx => $t) {
                    $frasaWaktu = $this->formatWaktuDeadlineNatural($t['deadline_carbon'], $now, $idx === 0);
                    $rincian[] = "tugas \"{$t['judul']}\" {$frasaWaktu}";
                }

                $jawaban = "Untuk mata kuliah {$namaMatkulAsli}, kamu memiliki {$kataAktif} tugas yang belum selesai: " . $this->gabungKalimatList($rincian) . ".";
                if (count($selesaiMatkul) > 0) {
                    $jawaban .= " (Serta " . count($selesaiMatkul) . " tugas lainnya pada mata kuliah ini sudah selesai).";
                }

                return [
                    'intent' => 'matkul',
                    'answer' => $jawaban,
                    'matched_tasks' => $tugasMatkul,
                ];
            }

            case 'tugas_selesai': {
                $jmlSelesai = count($tugasSelesai);
                $jmlBelum = count($tugasBelumSelesai);
                if ($jmlSelesai === 0) {
                    return [
                        'intent' => 'tugas_selesai',
                        'answer' => "Saat ini kamu belum memiliki tugas yang berstatus selesai (0 selesai), dan ada {$jmlBelum} tugas yang masih belum selesai.",
                        'matched_tasks' => $tugasBelumSelesai,
                    ];
                }

                $judulList = array_map(fn($t) => "\"{$t['judul']}\" ({$t['sumber']})", array_slice($tugasSelesai, 0, 5));
                return [
                    'intent' => 'tugas_selesai',
                    'answer' => "Kamu telah menyelesaikan {$this->angkaKeKata($jmlSelesai)} ({$jmlSelesai}) tugas sejauh ini, yaitu: " . $this->gabungKalimatList($judulList) . ".",
                    'matched_tasks' => $tugasSelesai,
                ];
            }

            case 'terlambat': {
                $terlambat = array_values(array_filter($tugasBelumSelesai, function ($t) use ($now) {
                    return $t['deadline_carbon'] && $t['deadline_carbon']->lessThan($now);
                }));

                if (count($terlambat) === 0) {
                    return [
                        'intent' => 'terlambat',
                        'answer' => 'Hebat! Kamu tidak memiliki tugas yang melewati batas waktu (terlambat). Semua tugas aktifmu masih dalam batas waktu pengerjaan.',
                        'matched_tasks' => [],
                    ];
                }

                $rincian = array_map(function ($t) {
                    $waktu = $this->formatTanggalJamLengkap($t['deadline_carbon']);
                    return "\"{$t['judul']}\" ({$t['sumber']}, deadline {$waktu})";
                }, $terlambat);

                return [
                    'intent' => 'terlambat',
                    'answer' => "Perhatian, kamu memiliki {$this->angkaKeKata(count($terlambat))} tugas yang sudah melewati waktu deadline dan belum selesai: " . $this->gabungKalimatList($rincian) . ".",
                    'matched_tasks' => $terlambat,
                ];
            }

            default: {
                $jmlBelum = count($tugasBelumSelesai);
                if ($jmlBelum === 0) {
                    return [
                        'intent' => 'semua_tugas',
                        'answer' => "Saat ini semua tugasmu (" . count($tugasSelesai) . " tugas) sudah selesai dikerjakan! Tidak ada tanggungan tugas aktif.",
                        'matched_tasks' => $tugasSelesai,
                    ];
                }

                $kataBelum = $this->angkaKeKata($jmlBelum);
                $rincian = [];
                foreach ($tugasBelumSelesai as $idx => $t) {
                    $frasaTugas = $this->formatFrasaTugasMatkul($t);
                    $frasaWaktu = $this->formatWaktuDeadlineNatural($t['deadline_carbon'], $now, $idx === 0);
                    $rincian[] = ($idx === 0 ? ucfirst($frasaTugas) : $frasaTugas) . ' ' . $frasaWaktu;
                }

                return [
                    'intent' => 'semua_tugas',
                    'answer' => "Kamu memiliki {$kataBelum} tugas aktif yang perlu dikerjakan. " . $this->gabungKalimatList($rincian) . ".",
                    'matched_tasks' => $tugasBelumSelesai,
                ];
            }
        }
    }

    private function formatFrasaTugasMatkul(array $t): string
    {
        $matkul = trim($t['sumber']);
        $judul = trim($t['judul']);
        if (strtolower($matkul) === strtolower($judul) || $matkul === 'Umum') {
            return "tugas {$judul}";
        }
        return "tugas {$matkul} (\"{$judul}\")";
    }

    /**
     * Menghasilkan kalimat waktu natural seperti contoh:
     * "harus dikumpulkan besok pukul 20.00", "dikumpulkan dalam tiga hari", "dikumpulkan hari Jumat pukul 13.00"
     */
    private function formatWaktuDeadlineNatural(?Carbon $dt, Carbon $now, bool $isFirst = false): string
    {
        if (!$dt) {
            return 'belum memiliki tanggal deadline spesifik';
        }

        $prefix = $isFirst ? 'harus dikumpulkan' : 'dikumpulkan';
        $jam = $dt->format('H.i');
        $startToday = $now->copy()->startOfDay();
        $startTarget = $dt->copy()->startOfDay();
        $diffDays = (int) $startToday->diffInDays($startTarget, false);

        if ($diffDays < 0) {
            $hariLewat = abs($diffDays);
            return "sudah melewati deadline {$hariLewat} hari lalu ({$this->namaHariIndo($dt)}, {$dt->format('d/m/Y')} pukul {$jam})";
        }
        if ($diffDays === 0) {
            return "{$prefix} hari ini pukul {$jam}";
        }
        if ($diffDays === 1) {
            return "{$prefix} besok pukul {$jam}";
        }
        if ($diffDays >= 2 && $diffDays <= 3) {
            $kataHari = $this->angkaKeKata($diffDays);
            return "{$prefix} dalam {$kataHari} hari (hari {$this->namaHariIndo($dt)} pukul {$jam})";
        }
        if ($diffDays >= 4 && $diffDays <= 7) {
            return "{$prefix} hari {$this->namaHariIndo($dt)} pukul {$jam}";
        }

        return "{$prefix} pada hari {$this->namaHariIndo($dt)}, {$dt->format('d')} {$this->namaBulanIndo($dt->month)} {$dt->year} pukul {$jam}";
    }

    private function formatSelisihRelatif(Carbon $dt, Carbon $now): string
    {
        $startToday = $now->copy()->startOfDay();
        $startTarget = $dt->copy()->startOfDay();
        $diffDays = (int) $startToday->diffInDays($startTarget, false);
        $jam = $dt->format('H.i');

        if ($diffDays < 0) {
            return 'sudah lewat ' . abs($diffDays) . ' hari yang lalu';
        }
        if ($diffDays === 0) {
            return "hari ini pukul {$jam}";
        }
        if ($diffDays === 1) {
            return "besok pukul {$jam}";
        }
        return "dalam {$this->angkaKeKata($diffDays)} hari lagi pada hari {$this->namaHariIndo($dt)} pukul {$jam}";
    }

    private function formatTanggalJamLengkap(?Carbon $dt): string
    {
        if (!$dt) return '-';
        return "hari {$this->namaHariIndo($dt)}, {$dt->day} {$this->namaBulanIndo($dt->month)} {$dt->year} pukul {$dt->format('H.i')}";
    }

    private function namaHariIndo(Carbon $dt): string
    {
        $map = [
            1 => 'Senin',
            2 => 'Selasa',
            3 => 'Rabu',
            4 => 'Kamis',
            5 => 'Jumat',
            6 => 'Sabtu',
            7 => 'Minggu',
        ];
        return $map[$dt->dayOfWeekIso] ?? 'Senin';
    }

    private function namaBulanIndo(int $month): string
    {
        $map = [
            1 => 'Januari',
            2 => 'Februari',
            3 => 'Maret',
            4 => 'April',
            5 => 'Mei',
            6 => 'Juni',
            7 => 'Juli',
            8 => 'Agustus',
            9 => 'September',
            10 => 'Oktober',
            11 => 'November',
            12 => 'Desember',
        ];
        return $map[$month] ?? '';
    }

    private function angkaKeKata(int $n): string
    {
        $map = [
            0 => 'nol',
            1 => 'satu',
            2 => 'dua',
            3 => 'tiga',
            4 => 'empat',
            5 => 'lima',
            6 => 'enam',
            7 => 'tujuh',
            8 => 'delapan',
            9 => 'sembilan',
            10 => 'sepuluh',
            11 => 'sebelas',
            12 => 'dua belas',
        ];
        return $map[$n] ?? (string) $n;
    }

    private function gabungKalimatList(array $items): string
    {
        $count = count($items);
        if ($count === 0) return '';
        if ($count === 1) return $items[0];
        if ($count === 2) return $items[0] . ' dan ' . $items[1];
        $last = array_pop($items);
        return implode(', ', $items) . ', dan ' . $last;
    }
}
