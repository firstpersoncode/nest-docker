import { Controller, Get } from '@nestjs/common';
import {
  version as packageVersion,
  name as packageName,
} from '../package.json';
import { MessageDto } from './dtos/common.dto';

@Controller()
export class AppController {
  constructor() {}

  @Get()
  get(): MessageDto<{ name: string; host: string; version: string }> {
    const ciTag = process.env.CI_TAG;
    const version = `${packageVersion}.${ciTag || '0'}`;

    return {
      message: process.env.APP_NAME,
      statusCode: 200,
      data: { name: packageName, host: process.env.APP_HOST, version },
    };
  }
}
