# rattle-web

Список задач, в котором один поток обслуживает и браузер, и PostgreSQL. HTTP-сервер и драйвер написаны на [Rattle](https://github.com/anthropics/rattle/tree/3237c1496bb7566637d2bacf51c67d8c984d4e56). Внутри одного ELF находятся сервер, HTML, CSS и JavaScript. Для хранения задач нужен локальный PostgreSQL.

**[Скачать готовый сервер или компилятор](https://github.com/ffebr/rattle-web/releases/tag/v0.1.0)** · Linux x86-64 с AVX2, включая WSL2 · Проверено с PostgreSQL 16

## Что интересного в коде

- [Сетевой слой](examples/native_web/src/net.rt) создаёт неблокирующие сокеты и вызывает Linux `poll` через стандартную библиотеку Rattle. [Цикл событий](examples/native_web/src/main.rt) хранит состояние каждого запроса и позицию частичной записи.
- [Драйвер PostgreSQL](examples/native_web/src/pg.rt) сам кодирует пакеты Parse, Bind, Describe, Execute и Sync. SQL и параметры передаются отдельно. Восемь соединений можно использовать повторно после ReadyForQuery в состоянии idle. В бинарнике нет libpq или внешнего async-рантайма.
- [Интеграционный тест](examples/native_web/test.py) берёт эксклюзивную блокировку таблицы и ждёт, пока все восемь запросов действительно застрянут в PostgreSQL. В это время `/health` должен ответить, а девятый запрос к БД — вернуть 503. После снятия блокировки тест проверяет, что пул снова работает.
- [Отдельная библиотека с доказательством](examples/pg_bounds) показывает, как Rattle ловит ошибку в одном символе. Временная замена `size < 4` на `size <= 4` отвергает корректное сообщение с пустым телом. Проверка AnTT указывает на нарушенный контракт `complete`.

**Граница доказательства.** Формально проверена функция [frame_end](examples/pg_bounds/src/lib.rt) в отдельном примере. В сервере работает собственный парсер. Сервер собирается в Rust-диалекте Rattle без формальной верификации и проверяется интеграционными тестами.

## Запуск без компиляции

Скачайте из [релиза](https://github.com/ffebr/rattle-web/releases/tag/v0.1.0) архив `rattle-web-linux-x86_64.tar.gz` и файл `SHA256SUMS`. Команды ниже рассчитаны на обычного пользователя Linux с одноимённой ролью PostgreSQL и доступом через peer. Если база `rattle_web` уже создана, пропустите `createdb`.

```bash
sha256sum --check --ignore-missing SHA256SUMS
tar -xzf rattle-web-linux-x86_64.tar.gz
cd rattle-web-linux-x86_64
export PGUSER="$(id -un)" PGDATABASE=rattle_web
createdb "$PGDATABASE"
psql -X -v ON_ERROR_STOP=1 -f schema.sql
./web
```

Откройте [127.0.0.1:8080](http://127.0.0.1:8080/). По умолчанию сервер использует `PORT=8080`, `PGSOCKET=/var/run/postgresql/.s.PGSQL.5432`, `PGUSER=rattle` и `PGDATABASE=rattle`. Для другого сокета задайте серверу `PGSOCKET`, а утилитам PostgreSQL — соответствующие `PGHOST` и `PGPORT`.

## Пересборка без многочасового bootstrap

Из корня этого репозитория выполните следующие команды. Нужны Bash, curl, tar, gzip и GNU coreutils. В SDK уже есть компилятор Rattle, AnTT и скомпилированная стандартная библиотека.

```bash
release=https://github.com/ffebr/rattle-web/releases/download/v0.1.0
curl -fLO "$release/rattle-sdk-linux-x86_64.tar.gz"
curl -fLO "$release/SHA256SUMS"
sha256sum --check --ignore-missing SHA256SUMS
tar -xzf rattle-sdk-linux-x86_64.tar.gz
bash build.sh
```

Запускайте `./examples/native_web/out/web` с переменными окружения из предыдущего раздела. Если SDK распакован в другом месте, задайте `RATTLE_SDK` равным пути к каталогу `rattle-sdk`.

## Проверки

Для тестов сервера используйте отдельную базу с суффиксом `_test`. Сценарий сам запускает тестовый процесс на порту 18080 и останавливает его после тестов. Понадобятся Python 3, curl и psql.

```bash
export PGUSER="$(id -un)" PGDATABASE=rattle_web_test
createdb "$PGDATABASE"
bash examples/native_web/smoke.sh
```

Для доказательства после распаковки SDK выполните `bash verify.sh`. Нужны Git, GCC и Bazel 9.3.1 или Bazelisk с именем `bazel`. При первом запуске скрипт загрузит закреплённую версию исходников Rattle в `.upstream`. Можно указать существующий клон через `RATTLE_UPSTREAM`. Библиотека должна пройти проверку, а испорченная копия — провалить её именно на цели `clause-complete`. Поэтому во второй части вывода ожидается сообщение об ошибке. Проверка логики и стандартной библиотеки при первом запуске занимает несколько минут и требует значительного объёма памяти.

Для четырёх модульных тестов через rustc с edition 2024 есть `bash examples/native_web/compat/build.sh`. Адаптер системных вызовов используется только в этой альтернативной сборке. Скрипты `examples/native_web/build.sh` и `compat/reference.sh` внутри примера предназначены для запуска после копирования примера в дерево исходников Rattle с результатами полного bootstrap.

## API и ограничения

| Маршрут | Результат |
|---|---|
| GET / | Страница задач |
| GET /health | Проверка цикла событий |
| GET /ready | Проверка соединения с PostgreSQL |
| GET /tasks | Последние 100 задач |
| POST /tasks | Создать задачу из текста в теле запроса |
| GET /tasks/{id} | Прочитать задачу |
| PATCH /tasks/{id} | Переключить статус |
| DELETE /tasks/{id} | Удалить задачу |

```bash
curl -H 'X-Rattle: 1' --data-binary 'Проверить сборку' http://127.0.0.1:8080/tasks
curl http://127.0.0.1:8080/tasks
```

Локальный эксперимент без авторизации пользователей. Изменяющие запросы требуют заголовок `X-Rattle: 1`. Принимаются только localhost и 127.0.0.1, один запрос на соединение, до 256 клиентов. Нет keep-alive и chunked. Драйвер работает через Unix-сокет, без TCP, TLS и SCRAM. Лимиты ответа БД составляют 1 МиБ и 4096 строк. Таймаут SQL равен 4 секундам.

## Откуда взялись бинарники

Неофициальная сборка [anthropics/rattle@3237c1496](https://github.com/anthropics/rattle/tree/3237c1496bb7566637d2bacf51c67d8c984d4e56). Компиляторы стадий 4 и 5 совпали побайтно. Для изучения bootstrap в релизе есть отдельный архив `rattle-stages-linux-x86_64.tar.gz` с AnTT и стадиями 1–5. Для сборки приложения достаточно SDK.

Чтобы собрать архивы самостоятельно, выполните [официальный bootstrap](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/README.md#building-from-source), затем из этого репозитория запустите `bash scripts/notices.sh /path/to/rattle` и `bash scripts/package.sh /path/to/rattle /path/to/dist`. Здесь первый путь указывает на корень клона с каталогами `antt` и `rattle`. В архивы включены лицензии и уведомления исходного проекта и его зависимостей.
