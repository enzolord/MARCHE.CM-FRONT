import { BadRequestException, Body, Controller, ForbiddenException, Get, HttpCode, Injectable, Module, Post, Put, HttpException, HttpStatus } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { ApiBearerAuth, ApiOperation, ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { InjectRepository } from '@nestjs/typeorm';
import { IsEnum, IsIn, IsInt, IsOptional, IsString, Length, Matches, Min } from 'class-validator';
import { createHash, randomInt } from 'crypto';
import { MoreThan, Repository } from 'typeorm';
import { config } from '../config';
import { CurrentUser, Public } from '../common/auth';
import { meView } from '../common/views';
import { Codes, LedgerService, NotificationsService, OrderFlow } from '../core/core.module';
import { LedgerKind, MobileMoney, QUARTIERS_DOUALA, Role, SELF_SERVICE_ROLES } from '../domain/enums';
import { OtpCode, User } from '../entities';

const PHONE = /^6\d{8}$/;

class OtpDto {
  @ApiProperty({ example: '677123456', description: 'Numéro camerounais à 9 chiffres' })
  @Matches(PHONE, { message: 'Numéro attendu : 6XXXXXXXX' })
  phone: string;
}

class VerifyDto extends OtpDto {
  @ApiProperty({ example: '123456' })
  @Matches(/^\d{6}$/)
  code: string;
}

class WithdrawDto {
  @ApiProperty({ example: 50000 })
  @IsInt()
  @Min(500)
  amount: number;

  @ApiProperty({ enum: MobileMoney })
  @IsEnum(MobileMoney)
  operator: MobileMoney;
}

class ProfileDto {
  @ApiPropertyOptional({ enum: SELF_SERVICE_ROLES, description: 'Choisi une seule fois, à la création du profil' })
  @IsOptional()
  @IsIn(SELF_SERVICE_ROLES)
  role?: Role;

  @ApiProperty({ example: 'Emmanuel Ngando' })
  @IsString()
  @Length(2, 80)
  name: string;

  @ApiPropertyOptional({ example: 'Saveurs du Littoral SARL' })
  @IsOptional()
  @IsString()
  @Length(2, 120)
  company?: string;

  @ApiProperty({ example: 'Missolé I' })
  @IsString()
  @Length(2, 60)
  city: string;

  @ApiPropertyOptional({ enum: QUARTIERS_DOUALA })
  @IsOptional()
  @IsIn(QUARTIERS_DOUALA)
  quartier?: string;

  @ApiPropertyOptional({ example: 'Littoral' })
  @IsOptional()
  @IsString()
  region?: string;

  @ApiPropertyOptional({ example: 'RC/DLA/2024/B/1234' })
  @IsOptional()
  @IsString()
  @Length(4, 40)
  rccm?: string;
}

const hash = (phone: string, code: string) => createHash('sha256').update(`${phone}:${code}:${config.jwtSecret}`).digest('hex');

@Injectable()
export class AccountService {
  constructor(
    @InjectRepository(User) private readonly users: Repository<User>,
    @InjectRepository(OtpCode) private readonly otps: Repository<OtpCode>,
    private readonly jwt: JwtService,
    private readonly codes: Codes,
  ) {}

  /** Envoie un code à 6 chiffres (3 demandes max. par tranche de 10 min). */
  async requestOtp(phone: string) {
    const recent = await this.otps.countBy({ phone, createdAt: MoreThan(new Date(Date.now() - 10 * 60_000)) });
    if (recent >= 3) throw new HttpException('Trop de demandes : réessayez dans 10 minutes', HttpStatus.TOO_MANY_REQUESTS);
    const code = String(randomInt(0, 1_000_000)).padStart(6, '0');
    await this.otps.save(this.otps.create({ phone, hash: hash(phone, code), expiresAt: new Date(Date.now() + 5 * 60_000) }));
    // En production : envoi par l'agrégateur SMS. En démo, le code est renvoyé.
    return { sent: true, expiresInSeconds: 300, ...(config.otpDevEcho ? { devCode: code } : {}) };
  }

  async verifyOtp(phone: string, code: string) {
    const otp = await this.otps.findOne({ where: { phone, used: false }, order: { createdAt: 'DESC' } });
    if (!otp || otp.expiresAt < new Date()) throw new BadRequestException('Code expiré : demandez-en un nouveau');
    if (otp.attempts >= 5) throw new HttpException('Trop d’essais : demandez un nouveau code', HttpStatus.TOO_MANY_REQUESTS);
    if (otp.hash !== hash(phone, code)) {
      otp.attempts++;
      await this.otps.save(otp);
      throw new BadRequestException('Code incorrect');
    }
    otp.used = true;
    await this.otps.save(otp);
    let user = await this.users.findOneBy({ phone });
    if (!user) user = await this.users.save(this.users.create({ phone, role: null }));
    const token = await this.jwt.signAsync({ sub: user.id, phone: user.phone });
    return { token, user: meView(user) };
  }

  async updateProfile(user: User, dto: ProfileDto) {
    if (dto.role) {
      if (user.role && user.role !== dto.role) throw new ForbiddenException('Le rôle ne peut plus être changé');
      if (!user.role) {
        user.role = dto.role;
        user.code = await this.codes.publicCode(dto.role);
      }
    }
    if (!user.role) throw new BadRequestException('Choisissez un rôle');
    if (user.role === Role.Transformateur && !dto.quartier && !user.quartier) throw new BadRequestException('Indiquez votre quartier de livraison à Douala');
    user.name = dto.name;
    user.company = dto.company ?? user.company;
    user.city = dto.city;
    user.quartier = dto.quartier ?? user.quartier;
    user.region = dto.region ?? user.region;
    user.rccm = dto.rccm ?? user.rccm;
    return meView(await this.users.save(user));
  }
}

@ApiTags('Compte')
@Controller()
export class AccountController {
  constructor(
    private readonly service: AccountService,
    private readonly ledger: LedgerService,
    private readonly notifications: NotificationsService,
    private readonly flow: OrderFlow,
  ) {}

  @Public()
  @Post('auth/otp')
  @HttpCode(200)
  @ApiOperation({ summary: 'Demander un code de connexion par SMS' })
  otp(@Body() dto: OtpDto) {
    return this.service.requestOtp(dto.phone);
  }

  @Public()
  @Post('auth/verifier')
  @HttpCode(200)
  @ApiOperation({ summary: 'Vérifier le code et obtenir un jeton' })
  verify(@Body() dto: VerifyDto) {
    return this.service.verifyOtp(dto.phone, dto.code);
  }

  @ApiBearerAuth()
  @Get('moi')
  me(@CurrentUser() user: User) {
    return meView(user);
  }

  @ApiBearerAuth()
  @Put('moi')
  @ApiOperation({ summary: 'Créer ou modifier son profil (le rôle est choisi une seule fois)' })
  update(@CurrentUser() user: User, @Body() dto: ProfileDto) {
    return this.service.updateProfile(user, dto);
  }

  @ApiBearerAuth()
  @Get('notifications')
  list(@CurrentUser() user: User) {
    return this.notifications.list(user);
  }

  @ApiBearerAuth()
  @Post('notifications/lues')
  @HttpCode(204)
  async read(@CurrentUser() user: User) {
    await this.notifications.markAllRead(user);
  }

  @ApiBearerAuth()
  @Get('portefeuille')
  @ApiOperation({ summary: 'Solde disponible et mouvements' })
  async wallet(@CurrentUser() user: User) {
    const [balance, entries] = await Promise.all([this.ledger.balance(user), this.ledger.history(user)]);
    return { balance, entries: entries.map((e) => ({ kind: e.kind, label: e.label, amount: e.amount, at: e.at })) };
  }

  @ApiBearerAuth()
  @Post('portefeuille/retrait')
  @ApiOperation({ summary: 'Retirer vers Mobile Money' })
  async withdraw(@CurrentUser() user: User, @Body() dto: WithdrawDto) {
    return this.flow.transaction(async (em) => {
      await em.query('SELECT pg_advisory_xact_lock(hashtext($1))', [user.id]);
      const balance = await this.ledger.balance(user);
      if (dto.amount > balance) throw new BadRequestException(`Solde insuffisant (${balance} FCFA)`);
      await this.ledger.post(em, { user, kind: LedgerKind.Retrait, label: `Retrait vers ${dto.operator === MobileMoney.Mtn ? 'MTN Mobile Money' : 'Orange Money'}`, amount: -dto.amount });
      return { balance: balance - dto.amount };
    });
  }
}

@Module({
  controllers: [AccountController],
  providers: [AccountService],
})
export class AccountModule {}
