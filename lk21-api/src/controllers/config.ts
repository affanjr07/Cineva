import { Request, Response } from 'express';

const DEFAULT_LK21_URL = 'https://tv13.lk21official.cc';
const DEFAULT_ND_URL = 'https://tv1.nontondrama.vip';
const DEFAULT_PLAYER_HOSTS =
    'lk21official.cc,lk21.de,videonode.de,nontondrama.vip,nontondrama.my,nontondrama.click,lk21online.de';

const stripTrailingSlash = (value: string): string => value.replace(/\/+$/, '');

/**
 * Controller for `/config` route.
 * Exposes upstream catalog hosts and player allowlist so mobile clients
 * do not need an app rebuild when upstream mirror domains rotate.
 */
export const getAppConfig = (_req: Request, res: Response): void => {
    const lk21Url = stripTrailingSlash(
        process.env.LK21_URL?.trim() || DEFAULT_LK21_URL
    );
    const ndUrl = stripTrailingSlash(
        process.env.ND_URL?.trim() || DEFAULT_ND_URL
    );
    const rawReferer =
        process.env.LK21_REFERER?.trim() || `${lk21Url}/`;
    const streamReferer = rawReferer.endsWith('/')
        ? rawReferer
        : `${rawReferer}/`;
    const rawHosts = process.env.PLAYER_HOSTS?.trim() || DEFAULT_PLAYER_HOSTS;
    const playerHostPatterns = rawHosts
        .split(',')
        .map((host) => host.trim())
        .filter(Boolean);

    res.status(200).json({
        lk21Url,
        ndUrl,
        streamReferer,
        ndReferer: `${ndUrl}/`,
        playerHostPatterns,
    });
};
