FROM alpine:3.19

RUN apk add --no-cache netcat-openbsd

EXPOSE 8000

CMD ["sh", "-c", "while true; do echo -e 'HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nOK' | nc -l -p 8000; done"]
