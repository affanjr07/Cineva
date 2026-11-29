import axios from '@/axios';
import cheerio from 'cheerio';
import { Request } from 'express';
import { IDownloads } from '@/types';
import { AxiosResponse } from 'axios';

/**
 * Scrape download mirror rows from an HTML table (`tbody > tr`).
 */
export const scrapeDownloads = async (
    req: Request,
    res: AxiosResponse
): Promise<IDownloads[]> => {
    const $: cheerio.Root = cheerio.load(res.data);
    const downloads: IDownloads[] = [];

    $('tbody > tr').each((i, el) => {
        const server = $(el).find('strong').text().trim();
        const link = $(el).find('a').attr('href') ?? '';
        const cls = $(el).find('a').attr('class') ?? '';
        const quality = cls.length >= 13 ? cls.substring(9, 13).trim() : '';

        if (link) {
            downloads.push({
                server: server || 'Download',
                link,
                quality: quality || 'HD',
            });
        }
    });

    return downloads;
};

/**
 * Extract external download page URL from an LK21 or NontonDrama detail page.
 */
export const extractDownloadPageUrl = (html: string): string | null => {
    const $: cheerio.Root = cheerio.load(html);
    let found: string | null = null;

    $('a[href]').each((_, el) => {
        const href = ($(el).attr('href') ?? '').trim();
        const text = $(el).text().trim().toLowerCase();
        if (!href || href.startsWith('#') || href.startsWith('javascript:')) {
            return;
        }
        if (
            href.includes('dadadidi') ||
            href.includes('dl.') ||
            text === 'download' ||
            text.includes('download film')
        ) {
            found = href;
            return false;
        }
    });

    return found;
};

/**
 * Legacy cookie helper preserved for compatibility when `DL_URL` is configured.
 */
export const getCookie = async (id: string) => {
    if (!process.env.DL_URL) {
        throw new Error('DL_URL is not configured');
    }
    const headers = {
        'content-type': 'application/x-www-form-urlencoded; charset=UTF-8',
        'Accept-Encoding': 'application/json',
    };
    const response = await axios.get(`${process.env.DL_URL}/get/${id}`, {
        headers,
    });
    const data = String(response.data);
    const search = "setCookie('validate'";
    const idx = data.indexOf(search);
    if (idx === -1) {
        throw new Error('validate cookie not found');
    }
    const hasil = data.substring(idx + 23, idx + 63);
    return 'validate=' + hasil;
};
