import { Transform, Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsBoolean,
  IsIn,
  IsInt,
  IsMongoId,
  IsNumber,
  IsNotEmpty,
  IsOptional,
  IsString,
  Matches,
  MaxLength,
  Max,
  Min,
  ValidateIf,
  ValidateNested,
} from 'class-validator';
import { IsDay, trim } from '../../common/validators.js';
import { WORK_TYPES } from '../../common/work.js';
import { PLOT_FACINGS } from '../../sites/site.schema.js';
import {
  BOOKING_TYPES,
  HOUSE_SPECS,
  LOAN_STATUSES,
  MANUAL_LOAN_STATUSES,
  PAYMENT_METHODS,
  PAYMENT_MODES,
  PAYMENT_PARTS,
} from '../booking.schema.js';

class CustomerDto {
  @Transform(trim)
  @IsString()
  @IsNotEmpty({ message: "Please enter the customer's name." })
  @MaxLength(150)
  name: string;

  @Transform(trim)
  @IsString()
  @Matches(/^(\+91)?[\s-]*(\d[\s-]*){10}$/, { message: 'Enter a 10-digit mobile number.' })
  mobile: string;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(200)
  email?: string;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(500)
  address?: string;

  @IsOptional()
  @ValidateIf((dto: CustomerDto) => dto.workType !== null)
  @IsIn(WORK_TYPES)
  workType?: string | null;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(150)
  workplace?: string;

  @IsOptional()
  @ValidateIf((dto: CustomerDto) => dto.monthlyIncomePaise !== null)
  @IsInt()
  @Min(0)
  monthlyIncomePaise?: number | null;

  @IsOptional()
  @ValidateIf((dto: CustomerDto) => dto.needsLoan !== null)
  @IsBoolean()
  needsLoan?: boolean | null;
}

class LoanDto {
  @Transform(trim)
  @IsString()
  @IsNotEmpty({ message: 'Please enter the bank name.' })
  @MaxLength(100)
  bankName: string;

  @IsInt()
  @Min(1)
  amountPaise: number;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(100)
  reference?: string;

  @IsIn(LOAN_STATUSES)
  status: string;
}

class PlanDto {
  @IsIn(PAYMENT_PARTS)
  part: string;

  @IsInt()
  @Min(1, { message: 'Enter the value of each part.' })
  valuePaise: number;

  @IsIn(PAYMENT_MODES)
  mode: string;

  @IsOptional()
  @ValidateNested()
  @Type(() => LoanDto)
  loan?: LoanDto | null;
}

export class HouseDetailsDto {
  @IsOptional()
  @IsInt()
  @Min(1, { message: 'Enter the rate per sq.ft.' })
  ratePerSqftPaise?: number | null;

  @IsOptional()
  @IsNumber()
  @Min(1, { message: 'Enter the built-up area.' })
  @Max(1_000_000)
  builtUpSqft?: number | null;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(20)
  floors?: string;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(40)
  houseType?: string;

  @IsOptional()
  @IsIn(HOUSE_SPECS)
  specification?: string | null;

  @IsOptional()
  @IsDay()
  startDate?: string | null;

  @IsOptional()
  @IsDay()
  handoverDate?: string | null;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(1000)
  notes?: string;
}

export class CreateBookingDto {
  @IsMongoId()
  siteId: string;

  /** Set when the plot was picked from the site's drawn layout. */
  @IsOptional()
  @IsString()
  plotId?: string | null;

  @Transform(trim)
  @IsString()
  @IsNotEmpty({ message: 'Please enter the plot number.' })
  @MaxLength(30)
  plotNumber: string;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(50)
  plotSize?: string | null;

  @IsOptional()
  @IsIn(PLOT_FACINGS)
  facing?: string | null;

  @ValidateNested()
  @Type(() => CustomerDto)
  customer: CustomerDto;

  @IsIn(BOOKING_TYPES)
  type: string;

  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(2)
  @ValidateNested({ each: true })
  @Type(() => PlanDto)
  plans: PlanDto[];

  /** What is being built; With Construction bookings only. */
  @IsOptional()
  @ValidateNested()
  @Type(() => HouseDetailsDto)
  house?: HouseDetailsDto | null;

  /**
   * What the customer paid at booking, by purpose (plot or construction).
   * Saved with the booking, so a booking never exists without them.
   */
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(2)
  @ValidateNested({ each: true })
  @Type(() => AddPaymentDto)
  initialPayments?: AddPaymentDto[];
}

export class AddPaymentDto {
  @IsIn(PAYMENT_PARTS)
  part: string;

  @IsInt()
  @Min(1, { message: 'Enter the amount received.' })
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

export class UpdateLoanStatusDto {
  @IsIn(MANUAL_LOAN_STATUSES, { message: 'A loan can be marked Applied or Sanctioned; disbursements set the rest.' })
  status: string;
}

/** Corrects an approved booking: its customer and its payment plans. */
export class UpdateBookingDto {
  @ValidateNested()
  @Type(() => CustomerDto)
  customer: CustomerDto;

  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(2)
  @ValidateNested({ each: true })
  @Type(() => PlanDto)
  plans: PlanDto[];

  /** Left out keeps the house details as they are. */
  @IsOptional()
  @ValidateNested()
  @Type(() => HouseDetailsDto)
  house?: HouseDetailsDto | null;
}
