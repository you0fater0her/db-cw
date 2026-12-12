# Курсовая работа

**по дисциплине «Базы данных»**

## База данных «a.chesnokov»

**Сеть коворкингов: площадки, рабочие места, участники, тарифы и бронирование**

СУБД PostgreSQL 17

|                      |                                       |
|----------------------|---------------------------------------|
| Учебное заведение    | СПбГУ                                 |
| Выполнил(а)          | Чесноков Антон                        |
| Группа               | 25.Б03-пу                             |
| Преподаватель        | Митрофанов Евгений Павлович           |
| Год                  | 2026                                  |

<div style="page-break-after: always;"></div>

## 1. Предметная область

База данных моделирует работу сети коворкингов. Сеть состоит из нескольких площадок в разных городах. На каждой площадке есть рабочие места четырёх типов: гибкое место без закрепления (hot desk), закреплённый стол (dedicated desk), отдельный кабинет (private office) и переговорная (meeting room). Места оснащены оборудованием и сервисами: мониторами, проекторами, системами видеосвязи, шкафчиками и другим. Клиенты сети (участники) оформляют тариф и бронируют места на определённый период времени.

Пользователи системы: участники, которые ищут и бронируют места; администраторы площадок, которые следят за загрузкой и оснащением; менеджмент сети, которому нужна сводная аналитика по площадкам и тарифам.

**Границы модели.** В базе учитываются площадки, места и их оснащение, участники и их тарифы, брони. Не учитываются: оплата и выставление счетов, приглашённые гости, повторяющиеся брони, контроль доступа и пропуска. Тариф хранит цену и количество включённых часов, но фактическое списание часов не моделируется.

**Вопросы, на которые отвечает база:**

- какие переговорные подходят для встречи на 10 и более человек;
- какие брони предстоят и кто их сделал;
- сколько мест на каждой площадке и чем они оснащены;
- какое место пользуется наибольшим спросом;
- какие тарифы приносят наибольшую загрузку мест и какова её стоимость по ставкам мест.

## 2. Описание схемы базы данных

Схема состоит из семи таблиц: пяти «объектных» (`coworking`, `workspace`, `member`, `plan`, `booking`) и справочника оснащения `amenity` со связующей таблицей `workspace_amenity`. Главными таблицами являются `member` (7 содержательных полей, не считая идентификаторов) и `workspace` (6 содержательных полей).

Первичные ключи во всех таблицах суррогатные: `bigint generated always as identity`. Названия таблиц и полей даны латиницей в стиле snake_case, таблицы названы в единственном числе, внешний ключ называется так же, как ключ, на который он ссылается. Для денег используется `numeric(8, 2)`, для моментов времени `timestamptz`, для периода брони `tstzrange`.


![Рисунок 1. ER-диаграмма базы данных](er.png)

*Рисунок 1. ER-диаграмма базы данных. Обозначения: PK первичный ключ, FK внешний ключ, UQ уникальный, UQ\* часть составного уникального ключа (`city` + `address` у `coworking`, `coworking_id` + `code` у `workspace`), EX участвует в ограничении EXCLUDE. Связи: 1 сторона «один», N сторона «многие».*

### Описание таблиц

**coworking.** Площадка сети.

| Поле | Тип | Ограничения | Назначение |
|---|---|---|---|
| `coworking_id` | bigint | PK, identity | идентификатор площадки |
| `name` | text | NOT NULL, UNIQUE | название площадки |
| `city` | text | NOT NULL | город |
| `address` | text | NOT NULL | адрес; пара (`city`, `address`) уникальна |
| `opened_on` | date | NOT NULL, CHECK ≥ 2000-01-01 | дата открытия (может быть в будущем для строящихся площадок) |

**plan.** Тариф участника.

| Поле | Тип | Ограничения | Назначение |
|---|---|---|---|
| `plan_id` | bigint | PK, identity | идентификатор тарифа |
| `name` | text | NOT NULL, UNIQUE | название тарифа |
| `monthly_price` | numeric(8,2) | NOT NULL, CHECK ≥ 0 | цена в месяц, руб. |
| `included_hours` | smallint | NULL допустим, CHECK ≥ 0 | включённые часы в месяц; NULL означает безлимит |
| `can_book_meeting_rooms` | boolean | NOT NULL, default false | разрешены ли переговорные |

**member.** Участник коворкинга (главная таблица).

| Поле | Тип | Ограничения | Назначение |
|---|---|---|---|
| `member_id` | bigint | PK, identity | идентификатор участника |
| `plan_id` | bigint | FK → plan, NOT NULL | тариф участника |
| `first_name` | text | NOT NULL, CHECK не пусто | имя |
| `last_name` | text | NOT NULL, CHECK не пусто | фамилия |
| `email` | text | NOT NULL, UNIQUE, CHECK формата | электронная почта |
| `phone` | text | NULL допустим | телефон; может быть не указан |
| `company` | text | NULL допустим | компания; у фрилансеров и студентов не указана |
| `joined_on` | date | NOT NULL, default current_date, CHECK ≥ 2000-01-01 | дата вступления |
| `is_active` | boolean | NOT NULL, default true | активен ли участник |

**workspace.** Рабочее место (главная таблица).

| Поле | Тип | Ограничения | Назначение |
|---|---|---|---|
| `workspace_id` | bigint | PK, identity | идентификатор места |
| `coworking_id` | bigint | FK → coworking, NOT NULL | площадка |
| `code` | text | NOT NULL; UNIQUE (`coworking_id`, `code`) | короткий код места на площадке, например HD-01 |
| `kind` | text | NOT NULL, CHECK из 4 значений | тип: hot_desk, dedicated_desk, private_office, meeting_room |
| `floor` | smallint | NOT NULL, CHECK от −3 до 50 | этаж (отрицательный означает подвал) |
| `capacity` | smallint | NOT NULL, CHECK от 1 до 100 | вместимость; у столов ровно 1 (отдельный CHECK) |
| `hourly_rate` | numeric(8,2) | NOT NULL, default 0, CHECK ≥ 0 | ставка за час, руб. |
| `is_active` | boolean | NOT NULL, default true | доступно ли место для брони |

**amenity.** Справочник оснащения.

| Поле | Тип | Ограничения | Назначение |
|---|---|---|---|
| `amenity_id` | bigint | PK, identity | идентификатор |
| `name` | text | NOT NULL, UNIQUE | название |
| `extra_price` | numeric(8,2) | NOT NULL, default 0, CHECK ≥ 0 | доплата в рублях за бронь; 0, если оснащение входит в цену |

**workspace_amenity.** Таблица-связка многие-ко-многим между местами и оснащением.

| Поле | Тип | Ограничения | Назначение |
|---|---|---|---|
| `workspace_id` | bigint | PK, FK → workspace (cascade) | место |
| `amenity_id` | bigint | PK, FK → amenity (restrict) | оснащение |
| `quantity` | smallint | NOT NULL, default 1, CHECK > 0 | количество единиц |

**booking.** Бронь места на период времени.

| Поле | Тип | Ограничения | Назначение |
|---|---|---|---|
| `booking_id` | bigint | PK, identity | идентификатор брони |
| `workspace_id` | bigint | FK → workspace, NOT NULL | забронированное место |
| `member_id` | bigint | FK → member, NOT NULL | кто забронировал |
| `period` | tstzrange | NOT NULL, CHECK, EXCLUDE | период [начало, конец) с часовым поясом |
| `title` | text | NULL допустим | название встречи |
| `status` | text | NOT NULL, CHECK из 3 значений | confirmed (подтверждена), cancelled (отменена), done (состоялась) |
| `people_count` | smallint | NOT NULL, CHECK > 0 | сколько человек придёт |
| `created_at` | timestamptz | NOT NULL, default now() | когда создана |

### Связи

| Связь | Тип | Реализация |
|---|---|---|
| площадка — места | 1 : N | `workspace.coworking_id` → `coworking` |
| тариф — участники | 1 : N | `member.plan_id` → `plan` |
| участник — брони | 1 : N | `booking.member_id` → `member` |
| место — брони | 1 : N | `booking.workspace_id` → `workspace` |
| места — оснащение | M : N | `workspace_amenity` (`workspace_id`, `amenity_id`) |

### Нормальные формы

**1НФ.** Все значения атомарны. Оснащение мест вынесено в отдельную таблицу, а не хранится списком в одном поле.

**2НФ.** В таблице-связке единственный неключевой атрибут `quantity` зависит от пары (место, оснащение) целиком: это число единиц данного оснащения именно в этом месте. Доплата `extra_price` зависит только от оснащения, поэтому хранится в `amenity`, а не в связке.

**3НФ.** Описания тарифа и площадки хранятся один раз в таблицах `plan` и `coworking`, а в зависимых таблицах находятся только ссылки; транзитивных зависимостей между неключевыми атрибутами нет. Текстовые поля `member.company` и `coworking.city` не выделены в отдельные таблицы сознательно: у компании и города в модели нет собственных атрибутов, которые зависели бы от них, а не от ключа строки, и они не являются самостоятельными сущностями в границах модели. Отклонений от третьей нормальной формы нет.

### Данные

Объём данных: `coworking` 9 строк, `plan` 9, `member` 35, `workspace` 20, `amenity` 9, `workspace_amenity` 57, `booking` 53.

В данных присутствуют граничные случаи: NULL в необязательных полях, нулевые значения (тариф «Разовый», ставка закреплённого стола, бесплатное оснащение), подвальный этаж, неактивные место и участник, площадка без мест, участник без броней, бронь на полную вместимость места, брони «впритык» и отменённая бронь, пересекающаяся по времени с действующей, два места с одинаковым наибольшим числом броней (запрос 8). Группа участников на тарифе «Студенческий» бронирует только гибкие места, не превышая включённых часов.

### Особенности

- Период брони хранится как `tstzrange` с границами «включая начало, исключая конец» (`[)`). Поэтому бронь 09:00–13:00 и бронь 13:00–18:00 одного места не пересекаются.
- Одно место нельзя забронировать на пересекающееся время; отменённые брони (`status = 'cancelled'`) этому правилу не подчиняются.
- Время в данных указано в часовом поясе +03 (московское).
- Схема не проверяет, что `people_count` не превышает `capacity`, и что тариф участника допускает переговорные: сравнение с другой таблицей потребовало бы триггера. Данные этим правилам соответствуют (проверено запросом по всей базе).

## 3. Ограничения целостности

| Вид | Где применён | Что обеспечивает |
|---|---|---|
| PRIMARY KEY | все семь таблиц; в связке составной (`workspace_id`, `amenity_id`) | однозначная идентификация строк |
| UNIQUE | `coworking.name`; (`coworking.city`, `address`); `plan.name`; `member.email`; (`workspace.coworking_id`, `code`); `amenity.name` | отсутствие дублей по естественным ключам |
| CHECK | формат email; цена, ставка, доплата не меньше 0; тип места, статус брони из допустимых значений; вместимость 1–100; `people_count` и `quantity` больше 0; допустимость периода брони; стол вмещает ровно одного человека | допустимость значений атрибутов и согласованность полей |
| FOREIGN KEY | все связи таблиц; ON DELETE RESTRICT для истории (площадки, места, участники, тарифы, оснащение), ON DELETE CASCADE для связки места с оснащением; ON UPDATE CASCADE везде | ссылочная целостность и сохранность истории |
| EXCLUDE | `ex_booking_no_overlap` на `booking`: (`workspace_id` WITH =, `period` WITH &&) WHERE status <> 'cancelled' | запрет пересекающихся по времени броней одного места; требует расширения `btree_gist` |

## 4. Индексы

Индекс создан на каждый внешний ключ (в ряде случаев ключ покрыт индексом, созданным для другой цели) и ещё индексы под конкретные запросы. Каждый индекс обоснован планом выполнения: запросом, для которого он создан, и сравнением планов до и после (разделы 5 и 6). Покрывающий индекс для запроса 4 проверен и отвергнут, потому что выигрыша не дал.

| Индекс | Таблица и столбцы | Для чего |
|---|---|---|
| `ix_member_plan_id` | `member` (`plan_id`) | внешний ключ на `plan`; запрос 9 |
| `ix_booking_member_start` | `booking` (`member_id`, `lower(period)`) | внешний ключ на `member`; запросы 9 и 10 |
| `ix_workspace_amenity_amenity_id` | `workspace_amenity` (`amenity_id`) | внешний ключ на `amenity` |
| `ix_booking_confirmed_start` | `booking` (`lower(period)`) WHERE `status = 'confirmed'` | запрос 5: только подтверждённые брони по времени начала |
| `ix_workspace_meeting_capacity` | `workspace` (`capacity`) WHERE `kind = 'meeting_room'` | запрос 1: только переговорные по вместимости |
| `ix_member_no_company` | `member` (`last_name`, `first_name`) WHERE `company IS NULL AND is_active` | запрос 2: только активные без компании |
| `ix_workspace_hourly_rate` | `workspace` (`hourly_rate DESC`, `workspace_id`) | запрос 3: порядок по ставке и LIMIT |
| индекс ограничения EXCLUDE (gist) | `booking` (`workspace_id`, `period`) | запрет пересечений; покрывает внешний ключ на `workspace` |
| индекс UNIQUE | `workspace` (`coworking_id`, `code`) | покрывает внешний ключ на `coworking` |
| первичный ключ связки | `workspace_amenity` (`workspace_id`, `amenity_id`) | покрывает внешний ключ на `workspace`; запрос 7 |

**Как получены планы.** На данных курсовой (20–50 строк) планировщик не показывает разницы между вариантами, поэтому планы сняты на тестовой базе `cw_test`. Её создаёт команда `make test`: берёт ту же схему `db/schema.sql` и наполняет её сгенерированными данными из `bench/seed_test.sql` (100 000 участников, 100 000 мест, 300 000 броней за три года, из них около 2 % подтверждённых будущих, около 3 % участников без компании). Затем `make explain` запускает `bench/explain.sql`: скрипт убирает индексы под запросы, снимает `EXPLAIN (ANALYZE, BUFFERS)`, создаёт индекс, обновляет статистику и снимает план снова. Основная база `a.chesnokov` и дамп при этом не затрагиваются. Абсолютное время зависит от машины, поэтому в тексте сравнивается тип узла плана (`Seq Scan`, `Index Scan`, `Bitmap Index Scan`) и порядок разницы во времени; точные значения видны на скриншотах.

```bash
make test       # тестовая база cw_test со сгенерированными данными
make explain    # планы до и после индексов
```

## 5. Простые запросы

Простые запросы выбирают данные из одной таблицы. Для каждого запроса приведены описание, реализация, результат и оптимизация (список индексов и планы).

### Запрос 1

**Описание.** Определить, какие переговорные комнаты подходят для встреч от 10 человек. Вывести идентификатор, площадку, код, вместимость и ставку за час; сначала самые вместительные, при равенстве вместимости по площадке и коду.

**Реализация.**

```sql
select workspace_id, coworking_id, code, capacity, hourly_rate
from workspace
where kind = 'meeting_room'
  and capacity >= 10
order by capacity desc, coworking_id, code;
```

**Результат.**

![Запрос 1. Результат](1.png)

**Оптимизация.** Создан индекс: `ix_workspace_meeting_capacity`.

Обоснование: индекс частичный, содержит только переговорные и упорядочен по вместимости, поэтому условие по вместимости и основная часть сортировки выполняются по индексу. До индекса план: `Seq Scan` по всей таблице `workspace` и сортировка. После индекса: `Index Scan Backward` по `ix_workspace_meeting_capacity` и `Incremental Sort`; `Execution Time` на скриншотах сокращается в десятки раз.

![Запрос 1. План до индекса](1_noindex.png)

![Запрос 1. План после индекса](1_index.png)

### Запрос 2

**Описание.** Получить список активных участников, у которых не указана компания (фрилансеры и студенты): идентификатор, имя, фамилия, email. Список нужен для адресной рассылки. Отсортировать по фамилии и имени.

**Реализация.**

```sql
select member_id, first_name, last_name, email
from member
where company is null
  and is_active
order by last_name, first_name;
```

**Результат.**

![Запрос 2. Результат](2.png)

**Оптимизация.** Создан индекс: `ix_member_no_company`.

Обоснование: индекс частичный по условию «компания не указана и участник активен», то есть содержит только нужные строки (около 3 % таблицы). До индекса план: `Seq Scan` по всей таблице `member` и сортировка. После индекса: `Bitmap Index Scan` по `ix_member_no_company` и `Bitmap Heap Scan`; время выполнения падает в полтора-три раза. Сортировка остаётся, так как результат большой и планировщик выбирает битовую карту.

![Запрос 2. План до индекса](2_noindex.png)

![Запрос 2. План после индекса](2_index.png)

### Запрос 3

**Описание.** Найти три самых дорогих места по ставке за час: идентификатор, площадка, код, тип, ставка. При равной ставке порядок определяется идентификатором места.

**Реализация.**

```sql
select workspace_id, coworking_id, code, kind, hourly_rate
from workspace
order by hourly_rate desc, workspace_id
limit 3;
```

**Результат.**

![Запрос 3. Результат](3.png)

**Оптимизация.** Создан индекс: `ix_workspace_hourly_rate`.

Обоснование: порядок индекса совпадает с `ORDER BY`, поэтому три нужные строки берутся с начала индекса без полной сортировки. До индекса план: `Seq Scan` по всей таблице и `top-N heapsort`. После индекса: `Index Scan` по `ix_workspace_hourly_rate` с остановкой после трёх строк; время выполнения падает в сотни раз.

![Запрос 3. План до индекса](3_noindex.png)

![Запрос 3. План после индекса](3_index.png)

### Запрос 4

**Описание.** Составить сводку по типам мест: количество мест каждого типа, средняя ставка за час и максимальная вместимость.

**Реализация.**

```sql
select kind,
       count(*)                   as workspaces_count,
       round(avg(hourly_rate), 2) as avg_hourly_rate,
       max(capacity)              as max_capacity
from workspace
group by kind
order by kind;
```

**Результат.**

![Запрос 4. Результат](4.png)

**Оптимизация.** Специальный индекс не создавался. Запрос читает все места, поэтому индекс не помогает. Для проверки был испробован покрывающий индекс `ix_workspace_kind_covering` на (`kind`) INCLUDE (`hourly_rate`, `capacity`) с актуальной картой видимости (`VACUUM`). Планировщик его не выбрал: в обоих случаях `Seq Scan` и `HashAggregate`, время с индексом и без него различается в пределах погрешности. Индекс увеличивает стоимость записи и ничего не даёт, поэтому в схему не включён.

![Запрос 4. План без индекса](4_noindex.png)

![Запрос 4. План с пробным покрывающим индексом](4_index.png)

## 6. Средние запросы

Средние запросы соединяют несколько таблиц по равенству значений в столбцах и группируют данные. Для каждого запроса приведены описание, реализация, результат и оптимизация.

### Запрос 5

**Описание.** Вывести предстоящие подтверждённые брони начиная с 8 декабря 2026: время начала и конца, площадка, код и тип места, фамилия и имя участника, название встречи. Отсортировать по времени начала, затем по названию площадки и коду места.

**Реализация.**

```sql
select lower(b.period) as starts_at,
       upper(b.period) as ends_at,
       c.name          as coworking_name,
       w.code          as workspace_code,
       w.kind,
       m.last_name,
       m.first_name,
       b.title
from booking as b
join workspace as w using (workspace_id)
join coworking as c using (coworking_id)
join member as m using (member_id)
where b.status = 'confirmed'
  and lower(b.period) >= timestamptz '2026-12-08 00:00+03'
order by starts_at, c.name, w.code;
```

**Результат.**

![Запрос 5. Результат](5.png)

**Оптимизация.** Создан индекс: `ix_booking_confirmed_start`.

Обоснование: индекс частичный по подтверждённым броням, упорядочен по времени начала; остальные соединения используют первичные ключи `workspace`, `coworking` и `member`. До индекса план: `Parallel Seq Scan` по всей таблице `booking`. После индекса: `Bitmap Index Scan` по `ix_booking_confirmed_start`; время выполнения сокращается примерно вдвое.

![Запрос 5. План до индекса](5_noindex.png)

![Запрос 5. План после индекса](5_index.png)

### Запрос 6

**Описание.** Определить, сколько рабочих мест на каждой площадке, включая площадки без мест (для них должен быть выведен ноль). Отсортировать по убыванию количества, затем по названию.

**Реализация.**

```sql
select c.name,
       c.city,
       count(w.workspace_id) as workspaces_count
from coworking as c
left join workspace as w using (coworking_id)
group by c.coworking_id, c.name, c.city
order by workspaces_count desc, c.name;
```

**Результат.**

![Запрос 6. Результат](6.png)

**Оптимизация.** Специальный индекс не создавался. Запрос обращается ко всем местам, поэтому планировщик выбирает последовательное чтение и хеш-соединение (`Hash Right Join`), а индекс на `workspace` здесь не нужен. Уникальный индекс `uq_workspace_coworking_code` остаётся на месте как индекс внешнего ключа `workspace.coworking_id`: он ускоряет выборку мест одной площадки и проверку при удалении площадки.

![Запрос 6. План](6_index.png)

### Запрос 7

**Описание.** Найти места, у которых не менее четырёх видов оснащения, и вывести площадку, код места, количество видов оснащения и их список через запятую в алфавитном порядке.

**Реализация.**

```sql
select c.name as coworking_name,
       w.code,
       count(*) as amenity_types,
       string_agg(a.name, ', ' order by a.name) as amenity_list
from workspace as w
join coworking as c using (coworking_id)
join workspace_amenity as wa using (workspace_id)
join amenity as a using (amenity_id)
group by w.workspace_id, c.name, w.code
having count(*) >= 4
order by amenity_types desc, c.name, w.code;
```

**Результат.**

![Запрос 7. Результат](7.png)

**Оптимизация.** Специальный индекс не создавался. В плане используются существующие индексы: первичный ключ связки `pk_workspace_amenity` (`Index Only Scan`, обращений к таблице нет), а также первичные ключи `pk_workspace`, `pk_coworking` и `pk_amenity`. Индекс `ix_workspace_amenity_amenity_id` нужен для внешнего ключа на `amenity` и в этом запросе не используется: справочник оснащения читается по своему первичному ключу.

![Запрос 7. План](7_index.png)

## 7. Сложные запросы

Сложные запросы используют общие табличные выражения (CTE), оконные функции, агрегаты с условиями на группы и соединение LATERAL. Везде, где можно, вместо подзапросов в условиях применены соединения. Для каждого запроса приведены описание, реализация и результат.

### Запрос 8

**Описание.** Определить самое популярное место по числу неотменённых броней. Если несколько мест имеют одинаковое наибольшее число броней, вывести все такие места: площадку, код и количество броней. Подзапросы заменены соединениями и оконной функцией. В данных два места делят первое место (по 9 броней), поэтому результат содержит две строки.

**Реализация.**

```sql
with cnt as (
    select w.workspace_id,
           c.name as coworking_name,
           w.code,
           count(b.booking_id) as bookings_count
    from workspace as w
    join coworking as c using (coworking_id)
    join booking as b on b.workspace_id = w.workspace_id
                     and b.status <> 'cancelled'
    group by w.workspace_id, c.name, w.code
),
ranked as (
    select cnt.*, rank() over (order by bookings_count desc) as place
    from cnt
)
select coworking_name, code, bookings_count
from ranked
where place = 1
order by coworking_name, code;
```

**Результат.**

![Запрос 8. Результат](8.png)

### Запрос 9

**Описание.** Составить рейтинг тарифов по суммарному числу часов, проведённых участниками в местах за ноябрь 2026 года (учитываются только состоявшиеся брони). Тариф учитывается, только если за период бронировали не менее двух разных его участников. Для каждого тарифа вывести также стоимость по ставкам мест, количество активных участников и место в рейтинге; тарифам с равным числом часов присваивается одинаковое место.

**Реализация.**

```sql
with nov as (
    select m.plan_id,
           b.member_id,
           extract(epoch from (upper(b.period) - lower(b.period))) / 3600.0 as hours,
           extract(epoch from (upper(b.period) - lower(b.period))) / 3600.0 * w.hourly_rate as cost
    from booking as b
    join member as m using (member_id)
    join workspace as w using (workspace_id)
    where b.status = 'done'
      and lower(b.period) >= timestamptz '2026-11-01 00:00+03'
      and lower(b.period) <  timestamptz '2026-12-01 00:00+03'
),
stats as (
    select plan_id,
           sum(hours)                 as total_hours,
           sum(cost)                  as total_cost,
           count(distinct member_id)  as active_members
    from nov
    group by plan_id
    having count(distinct member_id) >= 2
)
select p.name,
       round(s.total_hours, 2) as total_hours,
       round(s.total_cost, 2)  as total_cost,
       s.active_members,
       rank() over (order by s.total_hours desc) as place
from stats as s
join plan as p using (plan_id)
order by place, p.name;
```

**Результат.**

![Запрос 9. Результат](9.png)

### Запрос 10

**Описание.** Для каждого участника определить его последнюю неотменённую бронь: время начала, площадку, код места и заполненность места в процентах (количество человек относительно вместимости). Участники, у которых броней нет, должны остаться в результате с пустыми значениями. Участники с самыми поздними бронями выводятся первыми.

**Реализация.**

```sql
select m.last_name,
       m.first_name,
       lb.starts_at,
       lb.coworking_name,
       lb.workspace_code,
       lb.occupancy_pct
from member as m
left join lateral (
    select lower(b.period) as starts_at,
           c.name          as coworking_name,
           w.code          as workspace_code,
           round(b.people_count * 100.0 / w.capacity, 0) as occupancy_pct
    from booking as b
    join workspace as w using (workspace_id)
    join coworking as c using (coworking_id)
    where b.member_id = m.member_id
      and b.status <> 'cancelled'
    order by lower(b.period) desc
    limit 1
) as lb on true
order by lb.starts_at desc nulls last, m.last_name;
```

**Результат.**

![Запрос 10. Результат](10.png)

## Приложение. Запуск и состав работы

**Версия СУБД:** PostgreSQL 17 (расширение `btree_gist`, входящее в стандартную поставку).

**Репозиторий:** <https://github.com/you0fater0her/db-cw>

Загрузка дампа на чистом кластере:

```bash
psql -v ON_ERROR_STOP=1 -f a.chesnokov.sql postgres
```

Запуск через Docker и проверка запросов:

```bash
make db
make check
```

Тестовая база с большим объёмом данных и планы выполнения (отдельная база `cw_test`, основная не затрагивается):

```bash
make test
make explain
```

**Состав работы.**

- `a.chesnokov.sql`: SQL-дамп (удаление и создание базы в кодировке UTF8, все таблицы, ограничения, индексы и данные);
- `db/schema.sql`, `db/seed.sql`: схема и данные отдельными файлами;
- `queries/01_easy.sql … 10_hard.sql`: десять запросов;
- `bench/seed_test.sql`, `bench/explain.sql`: сгенерированные тестовые данные и сравнение планов до и после индексов (`make test`, `make explain`);
- `docs/report.md`, `docs/er.png`, `docs/er.mmd`: исходник отчёта, ER-диаграмма и её исходник для Graphviz, скриншоты запросов и планов;
- `docker-compose.yml`, `Makefile`, `README.md`: запуск одной командой.
