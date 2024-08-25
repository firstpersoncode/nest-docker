export class MessageDto<T> {
  message: string;
  statusCode: number;
  data: T;
}
