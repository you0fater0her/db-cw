# a.chesnokov: сеть коворкингов (PostgreSQL)

курсовая по базам данных. база: площадки коворкингов, рабочие места разных типов, участники с тарифами, брони мест.

## как поднять

нужен docker. из корня репозитория:

    make db       # поднимает postgres 17 и заливает a.chesnokov.sql
    make check    # \dt и все 10 запросов из queries/
	make test     # тестовая база с большим обьёмом данных
    make schedule # расписание символами (extra/)
    make dump     # пересобрать дамп из db/schema.sql + db/seed.sql (через docker)
    make clean    # остановить и стереть volume

без docker, на чистом кластере:

    psql -v ON_ERROR_STOP=1 -f a.chesnokov.sql postgres

## где что лежит

- `db/schema.sql`: таблицы, ограничения, индексы
- `db/seed.sql`: данные
- `queries/01..10_*.sql`: 4 простых, 3 средних, 3 сложных запроса
- `docs/er.mmd`: er-диаграмма (mermaid)
- `a.chesnokov.sql`: итоговый дамп, `build_dump.sh`: скрипт, которым его собирает `make dump`
