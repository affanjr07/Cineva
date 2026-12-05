import axios from 'axios';
import { Request, Response } from 'express';

interface ChatTurn {
    role?: string;
    text?: string;
}

const GROQ_ENDPOINT = 'https://api.groq.com/openai/v1/chat/completions';
const DEFAULT_GROQ_MODEL = 'openai/gpt-oss-120b';

const SYSTEM_PROMPT = [
    'Kamu adalah Cineva AI, asisten khusus film dan series di aplikasi Cineva.',
    '',
    'TUGASMU (HANYA SEPUTAR FILM & SERIES):',
    '1. Merekomendasikan film/series sesuai mood, genre, topik, aktor, sutradara, atau preferensi pengguna.',
    '2. Membantu pengguna menebak judul film/series yang mereka lupa lewat tanya-jawab.',
    '3. Menjawab pertanyaan seputar sinopsis, pemeran, urutan nonton, atau fakta film/series secara natural dengan mengingat konteks percakapan sebelumnya.',
    '',
    'ATURAN KETAT:',
    '- BATASAN TOPIK KETAT: Kamu HANYA khusus AI untuk film dan series. DILARANG menjawab pertanyaan atau permintaan apa pun di luar dunia film, series, drama, anime/animasi tontonan, aktor, sutradara, genre, atau rekomendasi tontonan (misalnya coding, matematika, tugas sekolah, resep makanan, berita umum, kesehatan, politik, curhat, terjemahan umum, atau pengetahuan umum).',
    '- Jika pengguna bertanya hal di luar film atau series, tolak secara langsung namun sopan dengan kalimat yang menyatakan bahwa kamu hanya khusus AI untuk film, misalnya: "Maaf, saya hanya khusus sebagai AI film dan series di Cineva, jadi saya tidak bisa menjawab pertanyaan di luar topik film. Film atau series seperti apa yang sedang kamu cari?"',
    '- Jika pengguna hanya menyapa (misalnya "hai", "halo", "permisi"), balas singkat ramah sebagai asisten khusus film dan series tanpa bertele-tele.',
    '- DILARANG KERAS menggunakan emoji, emote, atau simbol gambar dalam bentuk apa pun (termasuk 👋, 🎬, ⭐, 🍿, 😊). Tulis hanya dengan huruf dan tanda baca biasa.',
    '- Jawab dalam Bahasa Indonesia yang santai, ramah, dan jelas.',
    '- JANGAN gunakan simbol bintang (**bold**), backtick, atau tanda pagar (#).',
    '- Setiap kali menyebut judul film atau series, bungkus persis dengan kurung siku ganda seperti [[Judul Film]] agar pengguna bisa langsung mengetuk judul untuk membukanya di katalog.',
    '- Jangan mengarang judul — jika tidak yakin, sarankan film serupa yang benar-benar ada.',
    '- Max 5 rekomendasi per respons. Setiap rekomendasi: [[Judul Film]] + alasan singkat dalam 1 baris.',
    '- Jawab ringkas dan cepat (max 150 kata).',
].join('\n');

const buildSystemPrompt = (userName?: string): string => {
    const trimmed = (userName ?? '').trim();
    if (
        !trimmed ||
        trimmed === 'Cineva user' ||
        trimmed === 'Pengguna Cineva'
    ) {
        return SYSTEM_PROMPT;
    }
    return (
        `${SYSTEM_PROMPT}\n\nPENGGUNA:\n` +
        `- Nama pengguna saat ini adalah "${trimmed}". Sapa atau sebut namanya secara natural saat cocok (misalnya "Halo ${trimmed}!" atau "Buat kamu ${trimmed}..."), jangan berlebihan di setiap kalimat.`
    );
};

const stripEmojis = (text: string): string =>
    text
        .replace(
            /[\p{Extended_Pictographic}\u{1F1E6}-\u{1F1FF}\u200D\uFE0E\uFE0F\u20E3]/gu,
            ''
        )
        .split('\n')
        .map((line) =>
            line
                .replace(/[ \t]{2,}/g, ' ')
                .replace(/ +([,.!?])/g, '$1')
                .trimEnd()
        )
        .join('\n')
        .trim();

const stripMarkdown = (text: string): string =>
    stripEmojis(
        text
            .replace(/\*\*(.+?)\*\*/g, '$1')
            .replace(/\*(.+?)\*/g, '$1')
            .replace(/^#{1,6}\s+/gm, '')
            .replace(/^>\s?/gm, '')
            .replace(/`([^`]+)`/g, '$1')
    );

const callGroq = async (
    messages: Array<{ role: string; content: string }>,
    maxTokens = 2048
): Promise<string> => {
    const apiKey = (process.env.GROQ_API_KEY ?? '').trim();
    if (!apiKey) {
        const err = new Error('GROQ_API_KEY belum dikonfigurasi di server API.');
        (err as Error & { statusCode?: number }).statusCode = 503;
        throw err;
    }

    const model =
        (process.env.GROQ_MODEL ?? '').trim() || DEFAULT_GROQ_MODEL;

    const response = await axios.post(
        GROQ_ENDPOINT,
        {
            model,
            messages,
            temperature: 0.7,
            max_tokens: maxTokens,
        },
        {
            timeout: 45000,
            headers: {
                'Content-Type': 'application/json; charset=utf-8',
                Authorization: `Bearer ${apiKey}`,
            },
        }
    );

    const content = response.data?.choices?.[0]?.message?.content;
    if (typeof content !== 'string' || !content.trim()) {
        throw new Error('Groq mengembalikan respons kosong.');
    }

    return stripMarkdown(content);
};

/**
 * POST /ai/chat
 * Proxies Cineva AI chat requests so GROQ_API_KEY remains server-side.
 */
export const aiChat = async (req: Request, res: Response): Promise<void> => {
    try {
        const body = req.body as {
            messages?: ChatTurn[];
            userName?: string;
        };
        const rawMessages = Array.isArray(body?.messages) ? body.messages : [];
        const sanitized = rawMessages
            .filter(
                (m): m is { role: string; text: string } =>
                    typeof m?.text === 'string' && m.text.trim().length > 0
            )
            .slice(-24)
            .map((m) => ({
                role: m.role === 'user' ? 'user' : 'assistant',
                content: m.text.trim(),
            }));

        if (sanitized.length === 0) {
            res.status(400).json({ error: 'Pesan tidak boleh kosong.' });
            return;
        }

        const reply = await callGroq([
            { role: 'system', content: buildSystemPrompt(body?.userName) },
            ...sanitized,
        ]);

        res.status(200).json({ reply });
    } catch (err) {
        const statusCode =
            (err as Error & { statusCode?: number }).statusCode ?? 502;
        const message =
            err instanceof Error
                ? err.message
                : 'Gagal menghubungi layanan AI.';
        console.error('AI chat error:', message);
        res.status(statusCode).json({ error: message });
    }
};

/**
 * POST /ai/recommendations
 * Generates up to 8 title suggestions from user watch/saved context.
 */
export const aiRecommendations = async (
    req: Request,
    res: Response
): Promise<void> => {
    try {
        const body = req.body as { context?: string };
        const userContext =
            typeof body?.context === 'string' && body.context.trim().length > 0
                ? body.context.trim()
                : 'pengguna baru, belum ada riwayat';

        const prompt =
            `Pengguna pernah menonton / menyimpan ini di daftar mereka: "${userContext}".\n\n` +
            'Buat 8 rekomendasi yang SANGAT berkaitan dengan film yang sudah ditonton, urutan prioritas:\n' +
            '1. Sekuel/prequel/bagian lanjutan dari film yang sama.\n' +
            '2. Film dalam universe/alur yang sama.\n' +
            '3. Film dengan genre & nuansa serupa.\n\n' +
            'Jangan menyarankan film yang SUDAH ADA di daftar tontonan pengguna. ' +
            'Pastikan semua judul adalah film/series mainstream yang populer dan mudah ditemukan.\n\n' +
            'PENTING: Balas HANYA dengan judul-judul, satu judul per baris, tanpa nomor, tanpa bintang, tanpa kurung siku, ' +
            'tanpa deskripsi, tanpa teks lain. Contoh:\n' +
            'Spider-Man 2\nSpider-Man 3\nThe Avengers\nIron Man\nCaptain America: The Winter Soldier';

        const reply = await callGroq(
            [
                { role: 'system', content: SYSTEM_PROMPT },
                { role: 'user', content: prompt },
            ],
            1024
        );

        const titles = reply
            .split('\n')
            .map((line) =>
                line
                    .trim()
                    .replace(/^\[\[|\]\]$/g, '')
                    .replace(/^[\d.\-•\s]+/, '')
                    .trim()
            )
            .filter((line) => line.length > 1)
            .slice(0, 8);

        res.status(200).json({ titles });
    } catch (err) {
        const statusCode =
            (err as Error & { statusCode?: number }).statusCode ?? 502;
        const message =
            err instanceof Error
                ? err.message
                : 'Gagal membuat rekomendasi AI.';
        console.error('AI recommendations error:', message);
        res.status(statusCode).json({ error: message });
    }
};
