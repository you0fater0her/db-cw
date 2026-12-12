# работает и в windows (cmd/powershell), без sh и cat
DB   = a.chesnokov
DUMP = $(DB).sql
TESTDB = cw_test
PSQL = docker compose exec -T pg psql -U postgres -v ON_ERROR_STOP=1

.PHONY: db dump check test explain clean

# поднять постгрес, залить дамп
db:
	docker compose up -d --wait
	docker compose cp $(DUMP) pg:/tmp/dump.sql
	$(PSQL) -f /tmp/dump.sql

# пересобрать дамп из db/schema.sql + db/seed.sql
dump:
	docker run --rm -v "$(CURDIR):/w" -w /w alpine sh build_dump.sh

# таблицы + все 10 запросов
check:
	$(PSQL) -d $(DB) -c "\dt"
	docker compose cp queries pg:/tmp/
	docker compose exec -T pg sh -c "for f in /tmp/queries/*.sql; do echo == $$f; psql -U postgres -d $(DB) -v ON_ERROR_STOP=1 -f $$f; done"

# тестовая база cw_test: схема + много сгенерированных данных (bench/seed_test.sql), основная база не затрагивается
test:
	docker compose up -d --wait
	docker compose cp db pg:/tmp/
	docker compose cp bench pg:/tmp/
	$(PSQL) -d postgres -c "drop database if exists $(TESTDB) with (force)" -c "create database $(TESTDB) encoding 'UTF8' template template0"
	$(PSQL) -d $(TESTDB) -f /tmp/db/schema.sql -f /tmp/bench/seed_test.sql

# планы выполнения (до и после индексов) на тестовой базе, сначала make test
explain:
	docker compose cp bench pg:/tmp/
	$(PSQL) -d $(TESTDB) -f /tmp/bench/explain.sql
	
	# расписание в виде символов (день и по одному месту)
schedule:
	docker compose cp extra pg:/tmp/
	$(PSQL) -d $(DB) -f /tmp/extra/schedule_day.sql
	$(PSQL) -d $(DB) -f /tmp/extra/schedule_place.sql

clean:
	docker compose down -v
