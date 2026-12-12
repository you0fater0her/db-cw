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

-- запрос 3 (топ дорогих)
create index ix_workspace_hourly_rate on workspace (hourly_rate desc, workspace_id);
-- для запроса 4 (сводка по типам) отдельный индекс не нужен: он читает все места,
-- покрывающий индекс (kind) include (hourly_rate, capacity) проверен и выигрыша не дал, см. queries/explain.sql
