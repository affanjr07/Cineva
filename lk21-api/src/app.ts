import express from 'express';
import app from './server';

if (!express) {
    throw new Error('Express module failed to load.');
}

export default app;
