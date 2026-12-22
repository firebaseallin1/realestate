import { Transform } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsBoolean,
  IsIn,
  IsInt,
  IsNotEmpty,
  IsOptional,
  IsString,
  MaxLength,
  Min,
} from 'class-validator';
import { PAYMENT_METHODS } from '../../bookings/booking.schema.js';
import { IsDay, trim } from '../../common/validators.js';

export class SaveSupplierDto {
  @Transform(trim)
  @IsString()
  @IsNotEmpty({ message: "Enter the supplier's name." })
  @MaxLength(100)
  name: string;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(20)
  phone?: string;

  @IsOptional()
  @Transform(({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim().toUpperCase() : value))
  @IsString()
  @MaxLength(20)
  gstin?: string;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(100)
  supplies?: string;

  @IsOptional()
  @IsInt()
  @Min(0, { message: 'The opening balance cannot be negative.' })
  openingBalancePaise?: number;

  /** Other names their purchases were typed with. */
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(20)
  @IsString({ each: true })
  @MaxLength(100, { each: true })
  aliases?: string[];

  @IsOptional()
  @IsBoolean()
  active?: boolean;
}

export class PaySupplierDto {
  @IsInt()
  @Min(1, { message: 'Enter the amount paid.' })
  amountPaise: number;

  @IsDay()
  date: string;

  @IsIn(PAYMENT_METHODS)
  method: string;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(100)
  reference?: string;
}
