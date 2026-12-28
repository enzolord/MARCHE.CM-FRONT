import {
  CanActivate,
  createParamDecorator,
  ExecutionContext,
  ForbiddenException,
  Injectable,
  SetMetadata,
  UnauthorizedException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { JwtService } from '@nestjs/jwt';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Role } from '../domain/enums';
import { User } from '../entities';

const PUBLIC = 'public';
const ROLES = 'roles';

/** Route accessible sans jeton. */
export const Public = () => SetMetadata(PUBLIC, true);

/** Restreint une route à certains rôles. */
export const Roles = (...roles: Role[]) => SetMetadata(ROLES, roles);

/** Utilisateur connecté. */
export const CurrentUser = createParamDecorator((_: unknown, ctx: ExecutionContext): User => ctx.switchToHttp().getRequest().user);

export interface TokenPayload {
  sub: string;
  phone: string;
}

/** Garde globale : jeton JWT obligatoire, puis contrôle du rôle. */
@Injectable()
export class AuthGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    private readonly jwt: JwtService,
    @InjectRepository(User) private readonly users: Repository<User>,
  ) {}

  async canActivate(ctx: ExecutionContext): Promise<boolean> {
    const targets = [ctx.getHandler(), ctx.getClass()];
    if (this.reflector.getAllAndOverride<boolean>(PUBLIC, targets)) return true;
    const req = ctx.switchToHttp().getRequest();
    const header: string | undefined = req.headers?.authorization;
    if (!header?.startsWith('Bearer ')) throw new UnauthorizedException('Jeton manquant');
    let payload: TokenPayload;
    try {
      payload = await this.jwt.verifyAsync<TokenPayload>(header.slice(7));
    } catch {
      throw new UnauthorizedException('Jeton invalide ou expiré');
    }
    const user = await this.users.findOneBy({ id: payload.sub });
    if (!user) throw new UnauthorizedException('Compte introuvable');
    req.user = user;
    const roles = this.reflector.getAllAndOverride<Role[] | undefined>(ROLES, targets);
    if (roles && roles.length > 0) {
      if (!user.role) throw new ForbiddenException('Complétez votre profil');
      if (!roles.includes(user.role)) throw new ForbiddenException('Action réservée à : ' + roles.join(', '));
    }
    return true;
  }
}
