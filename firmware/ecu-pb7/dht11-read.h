/* The caller supplies cycle_count(), data_high(), drive_low(), release_data()
 * and delay_us(). The STM32 test runs the core and DWT counter at 8 MHz. */
enum dht_result {
    DHT_WAITING, DHT_VALID, DHT_IDLE_LOW, DHT_RELEASE_LOW,
    DHT_NO_REPLY, DHT_BAD_PREAMBLE, DHT_BIT_TIMEOUT, DHT_CHECKSUM
};

static int wait_level_end(unsigned level, unsigned timeout_us)
{
    unsigned start = cycle_count();
    while (data_high() == level) {
        if (cycle_count() - start >= timeout_us * 8u)
            return -1;
    }
    return (int)((cycle_count() - start) / 8u);
}

static enum dht_result read_dht(unsigned char data[5])
{
    if (!data_high())
        return DHT_IDLE_LOW;
    drive_low();
    delay_us(19000);
    release_data();
    if (wait_level_end(0, 18) < 0)
        return DHT_RELEASE_LOW;
    if (wait_level_end(1, 150) < 0)
        return DHT_NO_REPLY;
    if (wait_level_end(0, 150) < 30 || wait_level_end(1, 150) < 30)
        return DHT_BAD_PREAMBLE;

    for (unsigned bit = 0; bit < 40; ++bit) {
        if (wait_level_end(0, 120) < 0)
            return DHT_BIT_TIMEOUT;
        int high_us = wait_level_end(1, 120);
        if (high_us < 0)
            return DHT_BIT_TIMEOUT;
        data[bit / 8] = (unsigned char)((data[bit / 8] << 1) | (high_us > 45));
    }
    if ((unsigned char)(data[0] + data[1] + data[2] + data[3]) != data[4])
        return DHT_CHECKSUM;
    return DHT_VALID;
}
