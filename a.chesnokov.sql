drop database if exists "a.chesnokov" with (force);
create database "a.chesnokov" encoding 'UTF8' template template0;
\connect "a.chesnokov"
-- сеть коворкингов: площадки, места, участники с тарифами, брони мест
-- btree_gist нужен для exclude (room/workspace_id + период)

create extension if not exists btree_gist;

-- coworking = коворкинг (одна площадка сети)
create table coworking (
    coworking_id bigint generated always as identity,
    name         text not null,
    city         text not null,
    address      text not null,
    opened_on    date not null,         -- opened_on = дата открытия

    constraint pk_coworking primary key (coworking_id),
    constraint uq_coworking_name unique (name),
    constraint uq_coworking_city_address unique (city, address),
    constraint ck_coworking_opened_on check (opened_on >= date '2000-01-01')
);

-- plan = тариф (подписка участника)
create table plan (
    plan_id               bigint generated always as identity,
    name                  text not null,
    monthly_price         numeric(8, 2) not null,      -- цена в месяц
    included_hours        smallint,                    -- включённые часы, null = безлимит
    can_book_meeting_rooms boolean not null default false,  -- можно ли бронить переговорки

    constraint pk_plan primary key (plan_id),
    constraint uq_plan_name unique (name),
    constraint ck_plan_monthly_price check (monthly_price >= 0),
    constraint ck_plan_included_hours check (included_hours is null or included_hours >= 0)
);

-- member = участник коворкинга (клиент)
create table member (
    member_id  bigint generated always as identity,
    plan_id    bigint not null,
    first_name text not null,
    last_name  text not null,
    email      text not null,
    phone      text,             -- может не быть
    company    text,             -- company = компания, фрилансеры, студенты и прочие без неё
    joined_on  date not null default current_date,   -- joined_on = дата вступления
    is_active  boolean not null default true,        -- is_active = активен ли

    constraint pk_member primary key (member_id),
    constraint uq_member_email unique (email),
    constraint ck_member_email check (email ~ '^[^@]+@[^@]+$'),
    constraint ck_member_names check (length(first_name) > 0 and length(last_name) > 0),
    constraint ck_member_joined_on check (joined_on >= date '2000-01-01'),
    constraint fk_member_plan foreign key (plan_id)
        references plan (plan_id)
        on delete restrict on update cascade
);

-- workspace = рабочее место (стол, кабинет или переговорка)
create table workspace (
    workspace_id bigint generated always as identity,
    coworking_id bigint not null,
    code         text not null,                 -- code = короткий код места, типа HD-01
    kind         text not null,                 -- kind = тип места
    floor        smallint not null,             -- floor = этаж
    capacity     smallint not null,             -- capacity = вместимость
    hourly_rate  numeric(8, 2) not null default 0,   -- hourly_rate = ставка за час
    is_active    boolean not null default true,

    constraint pk_workspace primary key (workspace_id),
    constraint uq_workspace_coworking_code unique (coworking_id, code),
    -- hot_desk = гибкое место (садишься где свободно)
    -- dedicated_desk = закреплённый стол
    -- private_office = отдельный кабинет
    -- meeting_room = переговорная
    constraint ck_workspace_kind check (kind in ('hot_desk', 'dedicated_desk', 'private_office', 'meeting_room')),
    constraint ck_workspace_floor check (floor between -3 and 50),
    constraint ck_workspace_capacity check (capacity between 1 and 100),
    constraint ck_workspace_hourly_rate check (hourly_rate >= 0),
    -- за столом сидит один человек
    constraint ck_workspace_kind_capacity check (
        kind in ('private_office', 'meeting_room') or capacity = 1
    ),
    constraint fk_workspace_coworking foreign key (coworking_id)
        references coworking (coworking_id)
        on delete restrict on update cascade
);

-- amenity = удобство / оснащение
create table amenity (
    amenity_id  bigint generated always as identity,
    name        text not null,
    extra_price numeric(8, 2) not null default 0,   -- extra_price = доплата в рублях за бронь, 0 если входит в цену

    constraint pk_amenity primary key (amenity_id),
    constraint uq_amenity_name unique (name),
    constraint ck_amenity_extra_price check (extra_price >= 0)
);

-- m:n место <-> удобство
-- quantity = количество
create table workspace_amenity (
    workspace_id bigint not null,
    amenity_id   bigint not null,
    quantity     smallint not null default 1,

    constraint pk_workspace_amenity primary key (workspace_id, amenity_id),
    constraint ck_workspace_amenity_quantity check (quantity > 0),
    constraint fk_workspace_amenity_workspace foreign key (workspace_id)
        references workspace (workspace_id)
        on delete cascade on update cascade,
    constraint fk_workspace_amenity_amenity foreign key (amenity_id)
        references amenity (amenity_id)
        on delete restrict on update cascade
);

-- booking = бронь места
create table booking (
    booking_id   bigint generated always as identity,
    workspace_id bigint not null,
    member_id    bigint not null,
    period       tstzrange not null,    -- period = период времени (timestamp with tz range)
    title        text,                  -- title = название встречи, можно пустое
    status       text not null default 'confirmed',   -- confirmed подтверждена / cancelled отменена / done состоялась
    people_count smallint not null,     -- people_count = сколько человек придёт
    created_at   timestamptz not null default now(),  -- created_at = когда создана

    constraint pk_booking primary key (booking_id),
    constraint ck_booking_status check (status in ('confirmed', 'cancelled', 'done')),
    constraint ck_booking_people_count check (people_count > 0),
    constraint ck_booking_period check (
        not isempty(period) and not lower_inf(period) and not upper_inf(period)
        and lower_inc(period) and not upper_inc(period)
    ),
    -- одно место не бронится дважды на одно время, отменённые не считаем
    constraint ex_booking_no_overlap
        exclude using gist (workspace_id with =, period with &&)
        where (status <> 'cancelled'),
    constraint fk_booking_workspace foreign key (workspace_id)
        references workspace (workspace_id)
        on delete restrict on update cascade,
    constraint fk_booking_member foreign key (member_id)
        references member (member_id)
        on delete restrict on update cascade
);

-- индексы
-- workspace.coworking_id покрыт уникальным (coworking_id, code), booking.workspace_id покрыт gist от exclude
create index ix_member_plan_id on member (plan_id);
create index ix_workspace_amenity_amenity_id on workspace_amenity (amenity_id);
-- составной: и fk, и "последняя бронь участника"
create index ix_booking_member_start on booking (member_id, lower(period));

-- запрос 5, ближайшие брони
create index ix_booking_confirmed_start on booking (lower(period)) where status = 'confirmed';
-- запрос 1, большие переговорки
create index ix_workspace_meeting_capacity on workspace (capacity) where kind = 'meeting_room';
-- запрос 2, участники без компании
create index ix_member_no_company on member (last_name, first_name) where company is null and is_active;

-- запрос 3 (топ дорогих) и запрос 4 (сводка по типам)
create index ix_workspace_hourly_rate on workspace (hourly_rate desc, workspace_id);
-- include чтобы запрос 4 мог читать всё из индекса, без таблицы
create index ix_workspace_kind_covering on workspace (kind) include (hourly_rate, capacity);
insert into coworking (name, city, address, opened_on) values
    ('Хаб Центральный',  'Москва',          'ул. Тверская, 12',            '2019-03-01'),
    ('Хаб Сити',         'Москва',          'Пресненская наб., 10',        '2021-06-15'),
    ('Хаб Невский',      'Санкт-Петербург', 'Невский пр., 100',            '2020-01-20'),
    ('Хаб Васильевский', 'Санкт-Петербург', '6-я линия В.О., 25',          '2022-09-01'),
    ('Хаб Казань',       'Казань',          'ул. Баумана, 40',             '2020-10-05'),
    ('Хаб Урал',         'Екатеринбург',    'ул. Вайнера, 7',              '2021-02-14'),
    ('Хаб Сибирь',       'Новосибирск',     'Красный пр., 60',             '2023-04-03'),
    ('Хаб Волга',        'Нижний Новгород', 'ул. Большая Покровская, 12',  '2023-11-20'),
    ('Хаб Краснодар',    'Краснодар',       'ул. Красная, 33',             '2027-01-15');   -- ещё не открыт, мест нет

-- цены в рублях в месяц
insert into plan (name, monthly_price, included_hours, can_book_meeting_rooms) values
    ('Разовый',            0.00,      0,    false),   -- платишь только за часы
    ('Гибкий 10',          2900.00,   10,   false),
    ('Гибкий 40',          7900.00,   40,   true),
    ('Безлимит',           14900.00,  null, true),
    ('Закреплённый стол',  19900.00,  null, true),
    ('Студенческий',       1500.00,   10,   false),
    ('Ночной',             4900.00,   60,   false),   -- вечерний тариф
    ('Командный офис',     59000.00,  null, true),
    ('Корпоративный',      250000.00, null, true);

insert into member (plan_id, first_name, last_name, email, phone, company, joined_on, is_active) values
    (3, 'Елена',     'Ковалёва',  'elena.kovaleva@gmail.com',    '+7 916 200-00-01', 'Студия «Лист»',               '2022-02-01', true),
    (4, 'Иван',      'Смирнов',   'ivan.smirnov@gmail.com',      null,               'ИП Смирнов',                  '2021-07-12', true),
    (5, 'Мария',     'Попова',    'maria.popova@gmail.com',      '+7 916 200-00-03', null,                          '2023-01-09', true),
    (2, 'Павел',     'Беляев',    'pavel.belyaev@gmail.com',     '+7 925 200-00-04', 'Консалт Плюс',                '2023-05-22', true),
    (6, 'Анна',      'Новикова',  'anna.novikova@gmail.com',     null,               null,                          '2024-10-01', true),
    (1, 'Дмитрий',   'Орлов',     'dmitry.orlov@gmail.com',      '+7 903 200-00-06', null,                          '2024-03-18', true),
    (8, 'Алина',     'Захарова',  'alina.zaharova@gmail.com',    '+7 916 200-00-07', 'Студия «Горизонт»',           '2020-09-14', true),
    (9, 'Артём',     'Волков',    'artem.volkov@gmail.com',      '+7 926 200-00-08', 'Робо-Лаб',                    '2019-11-04', true),
    (3, 'Ольга',     'Морозова',  'olga.morozova@gmail.com',     '+7 916 200-00-09', 'Медиа Вектор',                '2022-08-29', true),
    (7, 'Максим',    'Соколов',   'maxim.sokolov@gmail.com',     null,               'Найткод',                     '2023-12-05', true),
    (4, 'Екатерина', 'Лебедева',  'ekaterina.lebedeva@gmail.com','+7 925 200-00-11', null,                          '2021-04-19', true),
    (2, 'Тимур',     'Валиев',    'timur.valiev@gmail.com',      '+7 917 200-00-12', 'Юридическая фирма «Право»',   '2024-02-12', false),
    (5, 'Юлия',      'Зайцева',   'yulia.zaytseva@gmail.com',    '+7 916 200-00-13', 'Фотостудия «Кадр»',           '2020-06-08', true),
    (6, 'Никита',    'Фёдоров',   'nikita.fedorov@gmail.com',    null,               null,                          '2024-09-23', true),
    (3, 'Светлана',  'Крылова',   'svetlana.krylova@gmail.com',  '+7 903 200-00-15', 'Бюро переводов «Слово»',      '2022-11-14', true),
    (8, 'Андрей',    'Григорьев', 'andrey.grigoriev@gmail.com',  '+7 926 200-00-16', 'Игровая студия «Пиксель»',    '2021-01-25', true),
    (1, 'Наталья',   'Гусева',    'natalia.guseva@gmail.com',    '+7 916 200-00-17', null,                          '2025-01-13', true),
    (7, 'Егор',      'Комаров',   'egor.komarov@gmail.com',      '+7 925 200-00-18', null,                          '2025-04-07', true);

-- hot_desk гибкое место, dedicated_desk закреплённый стол, private_office кабинет, meeting_room переговорная
-- ставка за час в рублях
insert into workspace (coworking_id, code, kind, floor, capacity, hourly_rate, is_active) values
    (1, 'HD-01', 'hot_desk',       1,  1,  250.00, true),
    (1, 'HD-02', 'hot_desk',       1,  1,  250.00, true),
    (1, 'DD-01', 'dedicated_desk', 2,  1,    0.00, true),
    (1, 'PO-01', 'private_office', 2,  4, 1800.00, true),
    (1, 'MR-01', 'meeting_room',   3, 10, 2200.00, true),
    (2, 'HD-01', 'hot_desk',       0,  1,  300.00, true),
    (2, 'MR-01', 'meeting_room',   1,  6, 1500.00, true),
    (2, 'PO-01', 'private_office', 1,  8, 3000.00, true),
    (3, 'HD-01', 'hot_desk',       1,  1,  350.00, true),
    (3, 'HD-02', 'hot_desk',       1,  1,  350.00, true),
    (3, 'DD-01', 'dedicated_desk', 2,  1,    0.00, true),
    (3, 'MR-01', 'meeting_room',   2, 12, 3200.00, true),
    (3, 'MR-02', 'meeting_room',   2, 20, 5000.00, true),
    (4, 'HD-01', 'hot_desk',       1,  1,  300.00, true),
    (4, 'PO-01', 'private_office', 3, 12, 4200.00, true),
    (5, 'MR-01', 'meeting_room',   1,  8, 2500.00, true),
    (5, 'HD-01', 'hot_desk',      -1,  1,  200.00, false),   -- подвал, неактивно(закрыто на ремонт)
    (6, 'PO-01', 'private_office', 1,  6, 2400.00, true),
    (7, 'HD-01', 'hot_desk',       1,  1,  250.00, true),
    (8, 'MR-01', 'meeting_room',   1,  6, 1300.00, true);

insert into amenity (name, extra_price) values
    ('Монитор',                     0),
    ('Стол с регулировкой высоты',  0),
    ('Маркерная доска',             0),
    ('Проектор',                    0),
    ('Система видеосвязи',          800.00),
    ('Доступ к принтеру',           0),
    ('Шкафчик',                     100.00),
    ('Телефонная кабинка',          0),
    ('Кофе-станция',                0);

insert into workspace_amenity (workspace_id, amenity_id, quantity) values
    (1, 1, 1), (1, 9, 1),
    (2, 1, 1), (2, 2, 1),
    (3, 1, 2), (3, 2, 1), (3, 7, 1),
    (4, 1, 2), (4, 3, 1), (4, 8, 1), (4, 9, 1),
    (5, 3, 1), (5, 4, 1), (5, 5, 1), (5, 9, 1),
    (6, 1, 1), (6, 9, 1),
    (7, 3, 1), (7, 4, 1), (7, 5, 1),
    (8, 1, 4), (8, 3, 1), (8, 6, 1), (8, 7, 4),
    (9, 1, 1), (9, 2, 1),
    (10, 1, 1), (10, 7, 1),
    (11, 1, 2), (11, 2, 1), (11, 7, 1),
    (12, 3, 2), (12, 4, 1), (12, 5, 1), (12, 9, 1),
    (13, 3, 2), (13, 4, 2), (13, 5, 1), (13, 6, 1), (13, 9, 1),
    (14, 1, 1), (14, 2, 1),
    (15, 1, 6), (15, 3, 2), (15, 6, 1), (15, 7, 12), (15, 8, 1),
    (16, 3, 1), (16, 4, 1), (16, 5, 1),
    (17, 7, 1),
    (18, 1, 3), (18, 3, 1), (18, 6, 1),
    (19, 1, 1),
    (20, 3, 1), (20, 4, 1);

-- +03 = московское время (без перехода на зимнее/летнее). status: done состоялась, confirmed подтверждена, cancelled отменена
insert into booking (workspace_id, member_id, period, title, status, people_count, created_at) values
    ( 1,  6, tstzrange('2026-11-02 09:00+03', '2026-11-02 17:00+03', '[)'), null,                      'done',      1, '2026-10-30 09:00+03'),
    ( 2,  5, tstzrange('2026-11-02 09:00+03', '2026-11-02 13:00+03', '[)'), null,                      'done',      1, '2026-10-30 09:00+03'),
    ( 2, 14, tstzrange('2026-11-02 13:00+03', '2026-11-02 18:00+03', '[)'), null,                      'done',      1, '2026-10-30 13:00+03'),
    ( 5,  1, tstzrange('2026-11-03 14:00+03', '2026-11-03 16:00+03', '[)'), 'Воркшоп по дизайну',      'done',      8, '2026-10-31 14:00+03'),
    (12,  9, tstzrange('2026-11-04 10:00+03', '2026-11-04 12:00+03', '[)'), 'Презентация клиенту',     'done',      6, '2026-11-01 10:00+03'),
    (13, 15, tstzrange('2026-11-05 09:00+03', '2026-11-05 17:00+03', '[)'), 'Встреча переводчиков',    'done',     18, '2026-11-02 09:00+03'),
    ( 4,  2, tstzrange('2026-11-05 08:00+03', '2026-11-05 18:00+03', '[)'), null,                      'done',      3, '2026-11-02 08:00+03'),
    ( 9,  4, tstzrange('2026-11-09 09:00+03', '2026-11-09 12:00+03', '[)'), null,                      'done',      1, '2026-11-06 09:00+03'),
    (10,  9, tstzrange('2026-11-09 09:00+03', '2026-11-09 17:00+03', '[)'), null,                      'done',      1, '2026-11-06 09:00+03'),
    ( 8,  7, tstzrange('2026-11-10 09:00+03', '2026-11-10 18:00+03', '[)'), 'Спринт студии',           'done',      6, '2026-11-07 09:00+03'),
    ( 7,  8, tstzrange('2026-11-11 15:00+03', '2026-11-11 17:00+03', '[)'), 'Созвон совета директоров','done',      5, '2026-11-08 15:00+03'),
    (16, 16, tstzrange('2026-11-12 10:00+03', '2026-11-12 11:30+03', '[)'), 'Ревью игрового дизайна',  'done',      8, '2026-11-09 10:00+03'),
    (15,  8, tstzrange('2026-11-16 09:00+03', '2026-11-16 18:00+03', '[)'), 'Демо-день роботов',       'done',     12, '2026-11-13 09:00+03'),
    (12,  1, tstzrange('2026-11-18 14:00+03', '2026-11-18 15:00+03', '[)'), 'Ревью',                   'cancelled', 4, '2026-11-15 14:00+03'),
    (12, 11, tstzrange('2026-11-18 14:00+03', '2026-11-18 16:00+03', '[)'), 'Ревью (перенесено)',      'done',      5, '2026-11-15 14:00+03'),
    ( 6, 17, tstzrange('2026-11-19 08:30+03', '2026-11-19 12:30+03', '[)'), null,                      'done',      1, '2026-11-16 08:30+03'),
    ( 5,  9, tstzrange('2026-11-20 10:00+03', '2026-11-20 11:00+03', '[)'), 'Быстрый звонок',          'done',      3, '2026-11-17 10:00+03'),
    (19, 18, tstzrange('2026-11-23 18:00+03', '2026-11-23 23:00+03', '[)'), null,                      'done',      1, '2026-11-20 18:00+03'),
    ( 3,  3, tstzrange('2026-11-24 09:00+03', '2026-11-24 17:00+03', '[)'), null,                      'done',      1, '2026-11-21 09:00+03'),
    (11, 13, tstzrange('2026-11-25 09:00+03', '2026-11-25 17:00+03', '[)'), null,                      'done',      1, '2026-11-22 09:00+03'),
    (14, 10, tstzrange('2026-11-26 18:00+03', '2026-11-26 23:00+03', '[)'), null,                      'done',      1, '2026-11-23 18:00+03'),
    ( 5,  1, tstzrange('2026-12-08 10:00+03', '2026-12-08 12:00+03', '[)'), 'Воркшоп по дизайну',      'confirmed', 8, '2026-12-05 10:00+03'),
    (12,  9, tstzrange('2026-12-09 10:00+03', '2026-12-09 12:00+03', '[)'), 'Презентация клиенту',     'confirmed', 6, '2026-12-06 10:00+03'),
    (13, 15, tstzrange('2026-12-10 09:00+03', '2026-12-10 17:00+03', '[)'), 'Встреча переводчиков',    'confirmed',20, '2026-12-07 09:00+03'),
    ( 8,  7, tstzrange('2026-12-11 09:00+03', '2026-12-11 18:00+03', '[)'), 'Спринт студии',           'confirmed', 6, '2026-12-08 09:00+03'),
    (16, 16, tstzrange('2026-12-14 10:00+03', '2026-12-14 12:00+03', '[)'), 'Ревью игрового дизайна',  'cancelled', 8, '2026-12-11 10:00+03'),
    ( 1,  6, tstzrange('2026-12-15 09:00+03', '2026-12-15 13:00+03', '[)'), null,                      'confirmed', 1, '2026-12-12 09:00+03'),
    (20, 16, tstzrange('2026-12-16 14:00+03', '2026-12-16 16:00+03', '[)'), 'Планирование',            'confirmed', 5, '2026-12-13 14:00+03'),
    ( 7,  8, tstzrange('2026-12-18 15:00+03', '2026-12-18 17:00+03', '[)'), 'Созвон совета директоров','confirmed', 4, '2026-12-15 15:00+03');
