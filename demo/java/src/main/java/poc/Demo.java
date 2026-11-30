package poc;

import org.apache.commons.lang3.StringUtils;

public final class Demo {
    public static void main(String[] args) throws InterruptedException {
        System.out.printf("%s is running on Java %s%n",
                StringUtils.capitalize("java demo"), Runtime.version());
        Thread.sleep(Long.MAX_VALUE);
    }
}
