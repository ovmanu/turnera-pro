import { bootstrapApplication } from '@angular/platform-browser';
import { appConfig } from './app/app.config';
import { App } from './app/app';
import { applyBrandColors } from './app/core/brand';

applyBrandColors();

bootstrapApplication(App, appConfig).catch((err) => console.error(err));
