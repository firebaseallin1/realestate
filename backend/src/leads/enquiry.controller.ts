import { Body, Controller, Get, HttpCode, Param, Post } from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { Public } from '../auth/public.decorator.js';
import { PublicEnquiryDto } from './dto/lead.dto.js';
import { EnquiryService } from './enquiry.service.js';

/** The form behind an enquiry QR code, open to anyone with the link. */
@Controller('enquiry')
@Public()
export class EnquiryController {
  constructor(private readonly enquiry: EnquiryService) {}

  @Get(':token')
  form(@Param('token') token: string) {
    return this.enquiry.form(token);
  }

  @Post(':token')
  @HttpCode(200)
  @Throttle({ default: { ttl: 60_000, limit: 10 } })
  submit(@Param('token') token: string, @Body() dto: PublicEnquiryDto) {
    return this.enquiry.submit(token, dto);
  }
}
