import axios from '@/axios';
import { NextFunction as Next, Request, Response } from 'express';
import {
    extractDownloadPageUrl,
    getCookie,
    scrapeDownloads,
} from '@/scrapers/download';
import { IDownloads } from '@/types';

type TController = (req: Request, res: Response, next?: Next) => Promise<void>;

async function resolveDownloadLinks(
    req: Request,
    detailUrl: string,
    legacySlug: string
): Promise<IDownloads[]> {
    const detailRes = await axios.get(detailUrl);
    const downloadPageUrl = extractDownloadPageUrl(String(detailRes.data));

    if (downloadPageUrl) {
        try {
            const pageRes = await axios.get(downloadPageUrl, { timeout: 8000 });
            const tableLinks = await scrapeDownloads(req, pageRes);
            if (tableLinks.length > 0) return tableLinks;
        } catch {
            // Download hosts often sit behind Cloudflare; return the page link so
            // the client can open it in an external browser.
        }
        return [
            {
                server: 'Open Download Page',
                link: downloadPageUrl,
                quality: 'Web',
            },
        ];
    }

    if (process.env.DL_URL) {
        const cookie = await getCookie(legacySlug);
        const verifyRes = await axios.post(
            'https://dl.lk21static.xyz/verifying.php',
            { slug: legacySlug },
            {
                headers: {
                    'content-type':
                        'application/x-www-form-urlencoded; charset=UTF-8',
                    'Accept-Encoding': 'application/json',
                    cookie,
                },
            }
        );
        return scrapeDownloads(req, verifyRes);
    }

    return [];
}

/**
 * Controller for `/movies/:id/download` route
 */
export const downloadMovie: TController = async (req, res) => {
    try {
        const movieId = req.params.id || req.originalUrl.split('/').reverse()[1];
        const payload = await resolveDownloadLinks(
            req,
            `${process.env.LK21_URL}/${movieId}`,
            movieId
        );
        res.status(200).json(payload);
    } catch (err) {
        console.error(err);
        res.status(400).json(null);
    }
};

/**
 * Controller for `/series/:id/downloads` route
 */
export const downloadSeries: TController = async (req, res) => {
    try {
        const rawId = req.params.id || req.originalUrl.split('/').reverse()[1];
        const { season = 1, episode = 1 } = req.query;

        const parts = rawId.split('-');
        const year = parts.pop();
        const seriesSlug = parts.join('-');
        const episodeSlug = year
            ? `${seriesSlug}-season-${season}-episode-${episode}-${year}`
            : `${rawId}-season-${season}-episode-${episode}`;

        const payload = await resolveDownloadLinks(
            req,
            `${process.env.ND_URL}/${episodeSlug}`,
            episodeSlug
        );
        res.status(200).json(payload);
    } catch (err) {
        console.error(err);
        res.status(400).json(null);
    }
};
